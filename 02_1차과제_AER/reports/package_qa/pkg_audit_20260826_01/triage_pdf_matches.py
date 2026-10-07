#!/usr/bin/env python3
"""Classify raw PDF pattern hits without printing matched values."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from pypdf import PdfReader
from pypdf.generic import ArrayObject, ByteStringObject, DictionaryObject, IndirectObject, StreamObject, TextStringObject


IP = re.compile(r"(?<!\d)(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?!\d)")
LICENSE = re.compile(r"(?i)\b(?:LM_LICENSE_FILE|CDS_LIC_FILE|SNPSLMD_LICENSE_FILE)\b|\b\d{4,5}@[A-Za-z0-9_.-]+\b")
PII = re.compile(r"(?i)\b[A-Z]:[\\/](?:Users|Documents and Settings)[\\/]|(?:^|[\s\"'])/home/|\baiasic\d{4,}\b|\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b")
TOOL_MARKERS = ("weasyprint", "pydyf", "libreoffice", "microsoft", "adobe", "acrobat", "ghostscript", "reportlab", "python")


def strings_from_raw(data: bytes) -> str:
    chunks = re.findall(rb"[\x20-\x7e]{6,}", data)
    return "\n".join(chunk.decode("ascii", errors="ignore") for chunk in chunks)


def semantic_strings(reader: PdfReader) -> list[str]:
    output: list[str] = []
    seen_indirect: set[tuple[int, int]] = set()

    def visit(obj) -> None:
        if isinstance(obj, IndirectObject):
            key = (obj.idnum, obj.generation)
            if key in seen_indirect:
                return
            seen_indirect.add(key)
            try:
                visit(obj.get_object())
            except Exception:
                return
            return
        if isinstance(obj, TextStringObject):
            output.append(str(obj))
            return
        if isinstance(obj, ByteStringObject):
            try:
                output.append(bytes(obj).decode("utf-8"))
            except Exception:
                pass
            return
        if isinstance(obj, StreamObject):
            # Traverse dictionary values but not decoded stream payloads; page text is handled separately.
            for value in obj.values():
                visit(value)
            return
        if isinstance(obj, DictionaryObject) or isinstance(obj, dict):
            for value in obj.values():
                visit(value)
            return
        if isinstance(obj, ArrayObject) or isinstance(obj, (list, tuple)):
            for value in obj:
                visit(value)

    visit(reader.trailer)
    return output


def main() -> int:
    path = Path(sys.argv[1])
    raw_text = strings_from_raw(path.read_bytes())
    reader = PdfReader(path)
    extracted_text = "\n".join(page.extract_text() or "" for page in reader.pages)
    semantic = "\n".join(semantic_strings(reader))
    metadata = {str(k): str(v) for k, v in (reader.metadata or {}).items() if str(v).strip()}
    metadata_text = "\n".join(metadata.values())
    creator_producer = "\n".join(metadata.get(key, "") for key in ("/Creator", "/Producer")).casefold()

    raw_ips = IP.findall(raw_text)
    meta_ips = IP.findall(metadata_text)
    semantic_ips = IP.findall(semantic)
    extracted_ips = IP.findall(extracted_text)
    raw_license = LICENSE.findall(raw_text)
    semantic_license = LICENSE.findall(semantic)
    extracted_license = LICENSE.findall(extracted_text)
    report = {
        "raw_ascii_ipv4_hits": len(raw_ips),
        "metadata_ipv4_hits": len(meta_ips),
        "semantic_object_ipv4_hits": len(semantic_ips),
        "extracted_page_text_ipv4_hits": len(extracted_ips),
        "all_semantic_ipv4_hits_are_metadata_hits": set(semantic_ips).issubset(set(meta_ips)),
        "all_raw_ipv4_hits_are_metadata_hits": set(raw_ips).issubset(set(meta_ips)),
        "creator_producer_has_known_tool_marker": any(marker in creator_producer for marker in TOOL_MARKERS),
        "raw_ascii_license_shape_hits": len(raw_license),
        "semantic_object_license_shape_hits": len(semantic_license),
        "extracted_page_text_license_shape_hits": len(extracted_license),
        "metadata_or_semantic_pii_shape_hits": len(PII.findall(metadata_text + "\n" + semantic)),
        "page_text_pii_shape_hits": len(PII.findall(extracted_text)),
        "team_identity_mentions_in_page_text": len(re.findall(r"\bNEXUS\b", extracted_text, flags=re.I)),
    }
    print(json.dumps(report, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
