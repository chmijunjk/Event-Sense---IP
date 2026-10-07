#!/usr/bin/env python3
"""Independent, read-only audit of the AER submission artifacts.

The only writes are an extraction copy and a JSON result inside this QA folder.
Matched secret values are never emitted; findings contain only type and location.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import posixpath
import re
import stat
import sys
import zipfile
from collections import Counter, defaultdict
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlparse
from xml.etree import ElementTree as ET


TEXT_SUFFIXES = {
    ".txt", ".md", ".csv", ".rpt", ".log", ".v", ".sv", ".sdc",
    ".tcl", ".csh", ".ps1", ".xdc", ".marker", ".xml", ".rels",
}
HASH_LINE = re.compile(r"^([0-9a-fA-F]{64})\s{2}(.+)$")
WINDOWS_RESERVED = {
    "con", "prn", "aux", "nul", *(f"com{i}" for i in range(1, 10)),
    *(f"lpt{i}" for i in range(1, 10)),
}

# These patterns intentionally detect credential classes, not any disclosed value.
SENSITIVE_PATTERNS = {
    "private_key": re.compile(r"-----BEGIN(?: [A-Z0-9]+)* PRIVATE KEY-----", re.I),
    "password_assignment": re.compile(
        r"(?i)(?:password|passwd|pwd|passphrase|비밀번호|암호)\s*[:=]\s*[\"']?[^\s<>{}\[\],;]{4,}"
    ),
    "ssh_login_command": re.compile(r"(?i)\b(?:ssh|scp|sftp)\s+(?:-[^\s]+\s+)*[^\s@]+@[^\s]+"),
    "windows_user_path": re.compile(r"(?i)\b[A-Z]:[\\/](?:Users|Documents and Settings)[\\/]"),
    "server_home_path": re.compile(r"(?i)(?:^|[\s\"'])/home/[^\s\"']+"),
    "unc_path": re.compile(r"\\\\[^\\\s]+\\[^\\\s]+"),
    "ipv4_address": re.compile(r"(?<!\d)(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?!\d)"),
    "email_address": re.compile(r"(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"),
    "server_account_shape": re.compile(r"(?i)\baiasic\d{4,}\b"),
    "ssh_private_material": re.compile(r"(?i)\b(?:known_hosts|authorized_keys|identityfile|hostkeyalias)\b"),
    "license_server_locator": re.compile(r"(?i)\b(?:LM_LICENSE_FILE|CDS_LIC_FILE|SNPSLMD_LICENSE_FILE)\b|\b\d{4,5}@[A-Za-z0-9_.-]+\b"),
    "aws_access_key": re.compile(r"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"),
    "github_token": re.compile(r"\bgh[pousr]_[A-Za-z0-9]{30,}\b"),
    "generic_bearer": re.compile(r"(?i)\b(?:authorization\s*:\s*bearer|bearer)\s+[A-Za-z0-9._~+/-]{16,}={0,2}"),
    "jwt": re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"),
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def add_issue(result: dict, severity: str, code: str, location: str, detail: str) -> None:
    result["findings"].append(
        {"severity": severity, "code": code, "location": location, "detail": detail}
    )


def safe_decode(data: bytes) -> str | None:
    for enc in ("utf-8", "utf-8-sig", "utf-16-le", "utf-16-be"):
        try:
            text = data.decode(enc)
        except UnicodeDecodeError:
            continue
        if "\x00" not in text[:1000] or enc.startswith("utf-16"):
            return text
    return None


def extracted_strings(data: bytes) -> str:
    ascii_chunks = re.findall(rb"[\x20-\x7e]{6,}", data)
    utf16_chunks = re.findall(rb"(?:[\x20-\x7e]\x00){6,}", data)
    parts = [chunk.decode("ascii", errors="ignore") for chunk in ascii_chunks]
    parts.extend(chunk.decode("utf-16-le", errors="ignore") for chunk in utf16_chunks)
    return "\n".join(parts)


def scan_sensitive(text: str, location: str, result: dict) -> None:
    for kind, pattern in SENSITIVE_PATTERNS.items():
        for match in pattern.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            # Security-warning prose may name these file types without containing material.
            if kind == "ssh_private_material" and not any(
                marker in text[max(0, match.start() - 80):match.end() + 80].lower()
                for marker in ("-----begin", "ssh-rsa ", "ssh-ed25519 ", "identityfile ")
            ):
                continue
            add_issue(
                result,
                "high" if kind in {"private_key", "password_assignment", "aws_access_key", "github_token", "generic_bearer", "jwt"} else "medium",
                f"sensitive_{kind}",
                f"{location}:line {line}",
                "potential sensitive value detected (value withheld)",
            )


def unsafe_zip_name(name: str) -> str | None:
    if "\x00" in name:
        return "NUL byte"
    normalized = name.replace("\\", "/")
    pure = PurePosixPath(normalized)
    if pure.is_absolute() or re.match(r"^[A-Za-z]:", normalized):
        return "absolute path"
    if ".." in pure.parts:
        return "parent traversal"
    for part in pure.parts:
        stem = part.rstrip(" .").split(".", 1)[0].casefold()
        if part.endswith((" ", ".")):
            return "trailing dot/space"
        if stem in WINDOWS_RESERVED:
            return "Windows reserved name"
    return None


def source_part_for_rels(rels_name: str) -> str:
    if rels_name == "_rels/.rels":
        return ""
    parent, rel_file = posixpath.split(rels_name)
    if not parent.endswith("/_rels") or not rel_file.endswith(".rels"):
        return ""
    source_parent = parent[:-6]
    return posixpath.join(source_parent, rel_file[:-5])


def audit_ooxml(data: bytes, location: str, result: dict) -> dict:
    out = {
        "parts": 0,
        "comments_parts": [],
        "tracked_change_elements": 0,
        "track_revisions_enabled": False,
        "macro_parts": [],
        "active_content_parts": [],
        "broken_internal_relationships": [],
        "external_relationships": [],
        "core_metadata_nonempty": [],
        "custom_properties": False,
    }
    try:
        with zipfile.ZipFile(__import__("io").BytesIO(data)) as doc:
            bad = doc.testzip()
            if bad:
                add_issue(result, "high", "docx_crc", location, "DOCX member CRC failure")
            names = doc.namelist()
            out["parts"] = len(names)
            for name in names:
                issue = unsafe_zip_name(name)
                if issue:
                    add_issue(result, "high", "docx_unsafe_path", f"{location}!{name}", issue)
                lower = name.casefold()
                if "vba" in lower or lower.endswith((".bin", ".xlam", ".dll", ".exe")):
                    out["macro_parts"].append(name)
                if any(token in lower for token in ("activex", "embeddings/", "oleobject", "customui/")):
                    out["active_content_parts"].append(name)
                if "comments" in lower and lower.endswith(".xml"):
                    out["comments_parts"].append(name)
                part = doc.read(name)
                if name.endswith((".xml", ".rels")):
                    text = part.decode("utf-8", errors="replace")
                    scan_sensitive(text, f"{location}!{name}", result)
                    out["tracked_change_elements"] += len(
                        re.findall(r"<w:(?:ins|del|moveFrom|moveTo)(?:\s|>)", text)
                    )
                    if re.search(r"<w:trackRevisions(?:\s|/|>)", text):
                        out["track_revisions_enabled"] = True

            if "docProps/custom.xml" in names:
                out["custom_properties"] = True
            if "docProps/core.xml" in names:
                core = ET.fromstring(doc.read("docProps/core.xml"))
                for child in core:
                    val = (child.text or "").strip()
                    if val:
                        out["core_metadata_nonempty"].append(child.tag.rsplit("}", 1)[-1])

            name_set = set(names)
            for rels_name in (n for n in names if n.endswith(".rels")):
                source = source_part_for_rels(rels_name)
                base = posixpath.dirname(source)
                try:
                    root = ET.fromstring(doc.read(rels_name))
                except ET.ParseError:
                    add_issue(result, "high", "docx_rels_xml", f"{location}!{rels_name}", "malformed relationships XML")
                    continue
                for rel in root:
                    target = rel.attrib.get("Target", "")
                    mode = rel.attrib.get("TargetMode", "")
                    rel_type = rel.attrib.get("Type", "").rsplit("/", 1)[-1]
                    if mode.casefold() == "external":
                        parsed = urlparse(unquote(target))
                        out["external_relationships"].append(
                            {"source": source or "package", "type": rel_type, "scheme": parsed.scheme.casefold() or "relative-file"}
                        )
                        # External file/UNC hyperlinks are validated against the outer package separately.
                        if parsed.scheme.casefold() in {"file", "smb"} or target.startswith(("\\\\", "/home/")) or re.match(r"^[A-Za-z]:", target):
                            add_issue(result, "high", "docx_external_local_path", f"{location}!{rels_name}", "absolute/local external relationship (target withheld)")
                    else:
                        normalized = posixpath.normpath(posixpath.join(base, unquote(target).replace("\\", "/")))
                        if normalized.startswith("../") or normalized not in name_set:
                            out["broken_internal_relationships"].append(
                                {"rels": rels_name, "type": rel_type}
                            )
            if out["macro_parts"]:
                add_issue(result, "high", "docx_macro", location, "macro/binary part present")
            if out["active_content_parts"]:
                add_issue(result, "high", "docx_active_content", location, "embedded/active content present")
            if out["comments_parts"]:
                add_issue(result, "medium", "docx_comments", location, "review comments remain")
            if out["tracked_change_elements"]:
                add_issue(result, "medium", "docx_tracked_changes", location, "tracked revision wrappers remain")
            if out["track_revisions_enabled"]:
                add_issue(result, "low", "docx_track_revisions_enabled", location, "track-revisions setting remains enabled")
            if out["broken_internal_relationships"]:
                add_issue(result, "high", "docx_broken_relationship", location, "one or more internal relationships are broken")
    except (zipfile.BadZipFile, KeyError, ET.ParseError) as exc:
        add_issue(result, "high", "docx_invalid", location, f"invalid DOCX container: {type(exc).__name__}")
    return out


def walk_pdf_names(obj, seen: set[int], hits: Counter) -> None:
    try:
        ident = id(obj)
        if ident in seen:
            return
        seen.add(ident)
        if hasattr(obj, "get_object"):
            obj = obj.get_object()
        if isinstance(obj, dict):
            for key, value in obj.items():
                key_s = str(key)
                if key_s in {"/JS", "/JavaScript", "/OpenAction", "/AA", "/Launch", "/EmbeddedFiles"}:
                    hits[key_s] += 1
                walk_pdf_names(value, seen, hits)
        elif isinstance(obj, (list, tuple)):
            for value in obj:
                walk_pdf_names(value, seen, hits)
    except Exception:
        return


def audit_pdf(path: Path, location: str, result: dict) -> dict:
    out = {"pages": None, "encrypted": None, "metadata_nonempty": [], "attachments": [], "active_names": {}, "widgets": 0}
    try:
        from pypdf import PdfReader
    except Exception as exc:
        result["limitations"].append(f"PDF semantic inspection unavailable: {type(exc).__name__}")
        return out
    try:
        reader = PdfReader(path)
        out["encrypted"] = bool(reader.is_encrypted)
        if reader.is_encrypted:
            add_issue(result, "medium", "pdf_encrypted", location, "PDF is encrypted")
            return out
        out["pages"] = len(reader.pages)
        metadata = reader.metadata or {}
        privacy_keys = {"/Author", "/Creator", "/Producer", "/Subject", "/Keywords", "/Title"}
        for key, value in metadata.items():
            if str(value).strip():
                out["metadata_nonempty"].append(str(key))
                if str(key) in privacy_keys:
                    scan_sensitive(str(value), f"{location}:metadata:{key}", result)
        try:
            out["attachments"] = sorted((reader.attachments or {}).keys())
        except Exception:
            pass
        hits = Counter()
        walk_pdf_names(reader.trailer, set(), hits)
        out["active_names"] = dict(hits)
        if hits:
            add_issue(result, "high", "pdf_active_content", location, "PDF contains active/action or embedded-file structures")
        text_pages = []
        for index, page in enumerate(reader.pages, 1):
            annots = page.get("/Annots") or []
            for annot in annots:
                try:
                    if annot.get_object().get("/Subtype") == "/Widget":
                        out["widgets"] += 1
                except Exception:
                    pass
            try:
                text_pages.append(page.extract_text() or "")
            except Exception as exc:
                result["limitations"].append(f"PDF page {index} text extraction failed: {type(exc).__name__}")
        scan_sensitive("\n".join(text_pages), f"{location}:extracted-text", result)
    except Exception as exc:
        add_issue(result, "high", "pdf_invalid", location, f"PDF inspection failed: {type(exc).__name__}")
    return out


def audit_image(path: Path, location: str, result: dict) -> dict:
    out = {"format": None, "size": None, "metadata_keys": [], "exif_tags_nonempty": []}
    try:
        from PIL import ExifTags, Image
    except Exception as exc:
        result["limitations"].append(f"Image metadata inspection unavailable: {type(exc).__name__}")
        return out
    try:
        with Image.open(path) as image:
            out["format"] = image.format
            out["size"] = list(image.size)
            out["metadata_keys"] = sorted(str(key) for key in image.info)
            for key, value in image.info.items():
                if isinstance(value, (str, bytes)):
                    text = value.decode("utf-8", errors="replace") if isinstance(value, bytes) else value
                    scan_sensitive(text, f"{location}:image-info:{key}", result)
            exif = image.getexif()
            for tag, value in exif.items():
                if value not in (None, "", b""):
                    name = ExifTags.TAGS.get(tag, str(tag))
                    out["exif_tags_nonempty"].append(str(name))
                    scan_sensitive(str(value), f"{location}:EXIF:{name}", result)
    except Exception as exc:
        add_issue(result, "medium", "image_invalid", location, f"image inspection failed: {type(exc).__name__}")
    return out


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("submission", type=Path)
    parser.add_argument("qa_dir", type=Path)
    args = parser.parse_args()
    submission = args.submission.resolve()
    qa_dir = args.qa_dir.resolve()
    zip_path = submission / "NEXUS_AER_1차_제출패키지.zip"
    result = {
        "submission": str(submission),
        "findings": [],
        "limitations": [],
        "outer_hashes": {},
        "zip": {},
        "docx": {},
        "pdf": {},
        "images": {},
    }

    sha_file = submission / "NEXUS_AER_1차_SHA256.txt"
    declared = {}
    for line_no, line in enumerate(sha_file.read_text(encoding="utf-8-sig").splitlines(), 1):
        if not line.strip():
            continue
        match = HASH_LINE.match(line)
        if not match:
            add_issue(result, "medium", "sha_manifest_format", f"{sha_file.name}:line {line_no}", "malformed checksum line")
            continue
        declared[match.group(2)] = match.group(1).lower()
    for name in ("NEXUS_AER_1차_보고서.docx", "NEXUS_AER_1차_보고서.pdf", "NEXUS_AER_1차_제출패키지.zip"):
        data = (submission / name).read_bytes()
        digest = sha256(data)
        result["outer_hashes"][name] = {"bytes": len(data), "sha256": digest, "declared_match": declared.get(name) == digest}
        if declared.get(name) != digest:
            add_issue(result, "high", "outer_hash_mismatch", name, "declared SHA-256 does not match")

    extraction = qa_dir / "extracted"
    if extraction.exists():
        raise RuntimeError("QA extraction directory already exists; refusing to overwrite")
    extraction.mkdir(parents=True)

    with zipfile.ZipFile(zip_path) as archive:
        infos = archive.infolist()
        names = [info.filename for info in infos]
        result["zip"]["entries"] = len(infos)
        result["zip"]["archive_comment_bytes"] = len(archive.comment)
        result["zip"]["crc_ok"] = archive.testzip() is None
        result["zip"]["encrypted_entries"] = sum(bool(info.flag_bits & 1) for info in infos)
        result["zip"]["timestamps"] = sorted({info.date_time for info in infos})
        result["zip"]["create_systems"] = dict(Counter(str(info.create_system) for info in infos))
        exact_dupes = [name for name, count in Counter(names).items() if count > 1]
        folded_dupes = [name for name, count in Counter(n.casefold() for n in names).items() if count > 1]
        result["zip"]["duplicate_names"] = len(exact_dupes)
        result["zip"]["casefold_duplicate_names"] = len(folded_dupes)
        if not result["zip"]["crc_ok"]:
            add_issue(result, "high", "zip_crc", zip_path.name, "ZIP CRC test failed")
        if exact_dupes or folded_dupes:
            add_issue(result, "high", "zip_duplicate_path", zip_path.name, "duplicate or case-colliding entry names")
        unsafe = []
        mode_issues = []
        long_paths = []
        total_uncompressed = 0
        largest_ratio = 0.0
        hashes_to_names = defaultdict(list)
        for info in infos:
            reason = unsafe_zip_name(info.filename)
            if reason:
                unsafe.append({"name": info.filename, "reason": reason})
            if len(info.filename) > 240:
                long_paths.append(info.filename)
            if info.flag_bits & 1:
                add_issue(result, "medium", "zip_encrypted_entry", info.filename, "encrypted entry")
            mode = (info.external_attr >> 16) & 0xFFFF
            if stat.S_ISLNK(mode):
                add_issue(result, "high", "zip_symlink", info.filename, "symbolic-link entry")
            if info.filename.endswith((".csh", ".sh")) and not (mode & stat.S_IXUSR):
                mode_issues.append(info.filename)
            total_uncompressed += info.file_size
            ratio = info.file_size / max(info.compress_size, 1)
            largest_ratio = max(largest_ratio, ratio)
            data = archive.read(info)
            hashes_to_names[sha256(data)].append(info.filename)
            if Path(info.filename).suffix.casefold() in TEXT_SUFFIXES:
                text = safe_decode(data)
                if text is None:
                    add_issue(result, "medium", "text_decode", info.filename, "text-like entry could not be decoded")
                else:
                    scan_sensitive(text, info.filename, result)
            else:
                scan_sensitive(extracted_strings(data), f"{info.filename}:binary-strings", result)
        result["zip"]["unsafe_paths"] = unsafe
        result["zip"]["long_paths"] = len(long_paths)
        result["zip"]["total_uncompressed_bytes"] = total_uncompressed
        result["zip"]["largest_compression_ratio"] = largest_ratio
        result["zip"]["nonexecutable_shell_scripts"] = mode_issues
        result["zip"]["duplicate_content_groups"] = [
            names for names in hashes_to_names.values() if len(names) > 1
        ]
        if unsafe:
            add_issue(result, "high", "zip_unsafe_path", zip_path.name, "unsafe archive path present")
        if long_paths:
            add_issue(result, "low", "zip_long_path", zip_path.name, "entry path exceeds 240 characters")
        if largest_ratio > 1000 or total_uncompressed > 500_000_000:
            add_issue(result, "high", "zip_bomb_shape", zip_path.name, "suspicious expansion characteristics")
        if mode_issues:
            add_issue(
                result,
                "medium",
                "repro_shell_not_executable",
                "ZIP:scripts/*.csh",
                "README uses ./script, but archived C-shell scripts lack executable permission",
            )

        archive.extractall(extraction)
        prefix_set = {PurePosixPath(name).parts[0] for name in names if PurePosixPath(name).parts}
        result["zip"]["top_level_prefixes"] = sorted(prefix_set)
        if len(prefix_set) != 1:
            add_issue(result, "medium", "zip_top_level", zip_path.name, "archive does not have exactly one top-level folder")

        prefix = next(iter(prefix_set)) if len(prefix_set) == 1 else ""
        required = [
            f"{prefix}/00_먼저읽기.txt",
            f"{prefix}/04_제출본/NEXUS_AER_1차_보고서.docx",
            f"{prefix}/04_제출본/NEXUS_AER_1차_보고서.pdf",
            f"{prefix}/04_제출본/README_재현방법.md",
            f"{prefix}/04_제출본/제출전_체크리스트.md",
            f"{prefix}/rtl/aer_v0_top.v",
            f"{prefix}/rtl/aer_v2_top.v",
            f"{prefix}/tb/tb_aer_integrated_compare.sv",
            f"{prefix}/scripts/run_final_regression_xsim.ps1",
            f"{prefix}/scripts/run_final_regression_xrun.csh",
            f"{prefix}/scripts/run_system_genus.csh",
            f"{prefix}/evidence/최종검증요약.md",
            f"{prefix}/PACKAGE_SHA256_MANIFEST.txt",
        ]
        missing = [name for name in required if name not in names]
        result["zip"]["required_missing"] = missing
        if missing:
            add_issue(result, "high", "zip_required_missing", zip_path.name, "one or more required package entries are absent")

        manifest_name = f"{prefix}/PACKAGE_SHA256_MANIFEST.txt"
        manifest_rows = {}
        malformed_rows = 0
        if manifest_name in names:
            for line in archive.read(manifest_name).decode("utf-8-sig").splitlines():
                match = HASH_LINE.match(line)
                if not match:
                    malformed_rows += 1
                    continue
                manifest_rows[match.group(2)] = match.group(1).lower()
            mismatches = []
            for entry_name, expected in manifest_rows.items():
                if entry_name not in names or sha256(archive.read(entry_name)) != expected:
                    mismatches.append(entry_name)
            unlisted = sorted(set(names) - set(manifest_rows))
            result["zip"]["manifest"] = {
                "rows": len(manifest_rows),
                "malformed_rows": malformed_rows,
                "mismatches": mismatches,
                "unlisted_entries": unlisted,
            }
            expected_unlisted = [manifest_name]
            if malformed_rows or mismatches or unlisted != expected_unlisted:
                add_issue(result, "high", "zip_manifest_invalid", manifest_name, "package hash manifest is incomplete or mismatched")

        outer_pairs = {
            f"{prefix}/04_제출본/NEXUS_AER_1차_보고서.docx": submission / "NEXUS_AER_1차_보고서.docx",
            f"{prefix}/04_제출본/NEXUS_AER_1차_보고서.pdf": submission / "NEXUS_AER_1차_보고서.pdf",
            f"{prefix}/04_제출본/README_재현방법.md": submission / "README_재현방법.md",
            f"{prefix}/04_제출본/제출전_체크리스트.md": submission / "제출전_체크리스트.md",
        }
        outer_matches = {}
        for inner, outer in outer_pairs.items():
            outer_matches[inner] = inner in names and archive.read(inner) == outer.read_bytes()
            if not outer_matches[inner]:
                add_issue(result, "high", "zip_outer_copy_mismatch", inner, "ZIP copy differs from standalone final artifact")
        result["zip"]["outer_copy_matches"] = outer_matches

        docx_inner = f"{prefix}/04_제출본/NEXUS_AER_1차_보고서.docx"
        if docx_inner in names:
            result["docx"] = audit_ooxml(archive.read(docx_inner), docx_inner, result)
            package_names = set(names)
            docx_dir = posixpath.dirname(docx_inner)
            broken_external_file_links = []
            with zipfile.ZipFile(__import__("io").BytesIO(archive.read(docx_inner))) as doc:
                rels = ET.fromstring(doc.read("word/_rels/document.xml.rels"))
                for rel in rels:
                    if rel.attrib.get("TargetMode", "").casefold() != "external":
                        continue
                    target = unquote(rel.attrib.get("Target", "")).replace("\\", "/")
                    parsed = urlparse(target)
                    if parsed.scheme:
                        continue
                    resolved = posixpath.normpath(posixpath.join(docx_dir, target))
                    if not (resolved in package_names or any(n.startswith(resolved.rstrip("/") + "/") for n in package_names)):
                        broken_external_file_links.append(rel.attrib.get("Type", "").rsplit("/", 1)[-1])
            result["docx"]["broken_packaged_file_hyperlinks"] = broken_external_file_links
            if broken_external_file_links:
                add_issue(result, "high", "docx_broken_packaged_hyperlink", docx_inner, "relative file hyperlink target is missing from package")

    # Standalone report and image metadata checks.
    result["pdf"] = audit_pdf(submission / "NEXUS_AER_1차_보고서.pdf", "NEXUS_AER_1차_보고서.pdf", result)
    standalone_docx = audit_ooxml((submission / "NEXUS_AER_1차_보고서.docx").read_bytes(), "NEXUS_AER_1차_보고서.docx", result)
    result["docx"]["standalone_matches_inner_summary"] = {
        key: standalone_docx.get(key) == result["docx"].get(key)
        for key in ("parts", "comments_parts", "tracked_change_elements", "track_revisions_enabled", "macro_parts", "active_content_parts", "broken_internal_relationships", "core_metadata_nonempty", "custom_properties")
    }
    for path in sorted((submission / "assets").glob("*")):
        if path.is_file():
            result["images"][path.name] = audit_image(path, f"assets/{path.name}", result)
            scan_sensitive(extracted_strings(path.read_bytes()), f"assets/{path.name}:binary-strings", result)

    # Scan filenames and standalone text artifacts without exposing matches.
    for path in submission.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(submission).as_posix()
        scan_sensitive(rel, f"filename:{rel}", result)
        if path.suffix.casefold() in TEXT_SUFFIXES:
            text = safe_decode(path.read_bytes())
            if text is not None:
                scan_sensitive(text, rel, result)
        elif path.suffix.casefold() not in {".zip", ".docx", ".pdf", ".png"}:
            scan_sensitive(extracted_strings(path.read_bytes()), f"{rel}:binary-strings", result)

    severity_rank = {"high": 3, "medium": 2, "low": 1, "info": 0}
    result["findings"].sort(key=lambda item: (-severity_rank[item["severity"]], item["code"], item["location"]))
    result["verdict"] = (
        "FAIL" if any(item["severity"] == "high" for item in result["findings"])
        else "PASS_WITH_FINDINGS" if result["findings"] else "PASS"
    )
    output = qa_dir / "audit_result.json"
    output.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["verdict"] != "FAIL" else 2


if __name__ == "__main__":
    raise SystemExit(main())
