#!/usr/bin/env python3
"""Report DOCX privacy/review-state facts without emitting property values."""

from __future__ import annotations

import io
import json
import re
import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

from PIL import Image


SENSITIVE = re.compile(
    r"(?i)\b[A-Z]:[\\/](?:Users|Documents and Settings)[\\/]"
    r"|(?:^|[\s\"'])/home/"
    r"|\baiasic\d{4,}\b"
    r"|(?<!\d)(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?!\d)"
    r"|\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"
)


def local(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]


def main() -> int:
    path = Path(sys.argv[1])
    report = {
        "core_nonempty_fields": [],
        "creator_present": False,
        "last_modified_by_present": False,
        "last_printed_present": False,
        "app_nonempty_fields": [],
        "app_privacy_fields_present": [],
        "custom_properties_present": False,
        "rsid_attributes": 0,
        "doc_variables": 0,
        "comments_or_people_parts": [],
        "review_revision_elements": 0,
        "sensitive_shape_hits_in_xml": 0,
        "embedded_images": [],
        "embedded_image_metadata_keys": {},
        "embedded_image_exif_nonempty": {},
        "team_identity_mentions_in_xml": 0,
    }
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        report["custom_properties_present"] = "docProps/custom.xml" in names
        report["comments_or_people_parts"] = sorted(
            name for name in names if any(token in name.casefold() for token in ("comments", "people.xml"))
        )
        if "docProps/core.xml" in names:
            root = ET.fromstring(archive.read("docProps/core.xml"))
            for child in root:
                value = (child.text or "").strip()
                field = local(child.tag)
                if value:
                    report["core_nonempty_fields"].append(field)
                if field == "creator" and value:
                    report["creator_present"] = True
                if field == "lastModifiedBy" and value:
                    report["last_modified_by_present"] = True
                if field == "lastPrinted" and value:
                    report["last_printed_present"] = True
        if "docProps/app.xml" in names:
            root = ET.fromstring(archive.read("docProps/app.xml"))
            for child in root:
                value = (child.text or "").strip()
                field = local(child.tag)
                if value:
                    report["app_nonempty_fields"].append(field)
                    if field.casefold() in {"company", "manager", "template", "hyperlinkbase"}:
                        report["app_privacy_fields_present"].append(field)
        for name in names:
            if not name.endswith((".xml", ".rels")):
                continue
            text = archive.read(name).decode("utf-8", errors="replace")
            report["rsid_attributes"] += len(re.findall(r"\bw:rsid[A-Za-z]*=", text))
            report["doc_variables"] += len(re.findall(r"<w:docVar(?:\s|>)", text))
            report["review_revision_elements"] += len(re.findall(r"<w:(?:ins|del|moveFrom|moveTo)(?:\s|>)", text))
            report["sensitive_shape_hits_in_xml"] += len(SENSITIVE.findall(text))
            report["team_identity_mentions_in_xml"] += len(re.findall(r"\bNEXUS\b", text, flags=re.I))
        for name in names:
            if not name.startswith("word/media/"):
                continue
            report["embedded_images"].append(name)
            try:
                with Image.open(io.BytesIO(archive.read(name))) as image:
                    report["embedded_image_metadata_keys"][name] = sorted(str(key) for key in image.info)
                    report["embedded_image_exif_nonempty"][name] = [
                        str(key) for key, value in image.getexif().items() if value not in (None, "", b"")
                    ]
            except Exception as exc:
                report["embedded_image_metadata_keys"][name] = [f"inspection_error:{type(exc).__name__}"]
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
