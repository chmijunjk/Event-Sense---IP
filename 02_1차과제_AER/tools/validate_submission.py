#!/usr/bin/env python3
"""Validate the final AER report artifacts before packaging."""

from __future__ import annotations

import re
import sys
import zipfile
from pathlib import Path
from urllib.parse import unquote

from docx import Document
from pypdf import PdfReader


ROOT = Path(__file__).resolve().parents[1]
SUBMISSION = ROOT / "04_제출본"
DOCX = SUBMISSION / "NEXUS_AER_1차_보고서.docx"
PDF = SUBMISSION / "NEXUS_AER_1차_보고서.pdf"
DRAFT = SUBMISSION / "AER_1차_보고서_내용초안.md"


def fail(message: str) -> None:
    raise AssertionError(message)


def extract_docx_text(document: Document) -> str:
    parts = [p.text for p in document.paragraphs]
    for table in document.tables:
        for row in table.rows:
            parts.extend(cell.text for cell in row.cells)
    return "\n".join(parts)


def check_no_placeholders(text: str, label: str) -> None:
    patterns = (
        r"\[\[[A-Z0-9_ -]+\]\]",
        r"\bTBD\b",
        r"\bTODO\b",
        r"<INSERT[^>]*>",
    )
    for pattern in patterns:
        if re.search(pattern, text, flags=re.IGNORECASE):
            fail(f"{label}: unresolved placeholder matching {pattern!r}")


def check_no_connection_details(text: str, label: str) -> None:
    # Submission artifacts must not expose a server endpoint or login command.
    if re.search(r"(?<!\d)(?:\d{1,3}\.){3}\d{1,3}(?!\d)", text):
        fail(f"{label}: IPv4 address found")
    if re.search(r"\b(?:ssh|scp)\s+[^\s]+@", text, flags=re.IGNORECASE):
        fail(f"{label}: remote login command found")


def check_docx() -> tuple[int, int, int]:
    if not DOCX.is_file():
        fail(f"missing DOCX: {DOCX}")
    document = Document(DOCX)
    text = extract_docx_text(document)
    check_no_placeholders(text, "DOCX")
    check_no_connection_details(text, "DOCX")

    required = (
        "AER_FINAL_XSIM_PASS cases=5",
        "AER_FINAL_XRUN_PASS cases=5",
        "11.765%",
        "333.3 MHz",
        "transmitter-only",
        "vectorless",
        "7,795 cycle",
        "data/tag wire-cycle",
        "209 cells",
        "set_driving_cell",
    )
    for token in required:
        if token not in text:
            fail(f"DOCX: required evidence text missing: {token}")

    if len(document.inline_shapes) != 4:
        fail(f"DOCX: expected 4 figures, found {len(document.inline_shapes)}")
    if "directed/randomized" in text:
        fail("DOCX: obsolete directed/randomized claim found")
    if len(document.tables) < 8:
        fail(f"DOCX: expected at least 8 tables, found {len(document.tables)}")

    props = document.core_properties
    for field_name in ("author", "last_modified_by", "comments"):
        value = getattr(props, field_name, None)
        if value and str(value).strip().lower() not in {"nexus", ""}:
            fail(f"DOCX metadata {field_name} is not scrubbed: {value!r}")

    broken_links: list[str] = []
    with zipfile.ZipFile(DOCX) as archive:
        rels = archive.read("word/_rels/document.xml.rels").decode("utf-8")
        targets = re.findall(
            r'Target="([^"]+)"[^>]*TargetMode="External"', rels
        )
        for raw_target in targets:
            target = unquote(raw_target.replace("\\", "/"))
            if re.match(r"^[a-z][a-z0-9+.-]*:", target, flags=re.IGNORECASE):
                continue
            candidate = (SUBMISSION / target).resolve()
            if not candidate.exists():
                broken_links.append(target)
    if broken_links:
        fail(f"DOCX: broken relative link target(s): {broken_links}")

    return len(document.paragraphs), len(document.tables), len(document.inline_shapes)


def check_pdf() -> tuple[int, int]:
    if not PDF.is_file():
        fail(f"missing PDF: {PDF}")
    reader = PdfReader(PDF)
    if len(reader.pages) != 24:
        fail(f"PDF: expected 24 pages, found {len(reader.pages)}")
    text = "\n".join(page.extract_text() or "" for page in reader.pages)
    check_no_placeholders(text, "PDF")
    check_no_connection_details(text, "PDF")
    for token in (
        "AER_FINAL_XSIM_PASS",
        "AER_FINAL_XRUN_PASS",
        "333.3 MHz",
        "7,795 cycle",
        "data/tag wire-cycle",
        "209 cells",
        "set_driving_cell",
    ):
        if token not in text:
            fail(f"PDF: required evidence text missing: {token}")
    if "directed/randomized" in text:
        fail("PDF: obsolete directed/randomized claim found")
    return len(reader.pages), len(text)


def main() -> int:
    draft_text = DRAFT.read_text(encoding="utf-8")
    check_no_placeholders(draft_text, "Markdown source")
    check_no_connection_details(draft_text, "Markdown source")
    if "directed/randomized" in draft_text:
        fail("Markdown source: obsolete directed/randomized claim found")

    paragraphs, tables, figures = check_docx()
    pages, pdf_chars = check_pdf()
    print(
        "AER_SUBMISSION_VALIDATION_PASS "
        f"docx_paragraphs={paragraphs} tables={tables} figures={figures} "
        f"pdf_pages={pages} pdf_text_chars={pdf_chars}"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"AER_SUBMISSION_VALIDATION_FAIL {exc}", file=sys.stderr)
        raise
