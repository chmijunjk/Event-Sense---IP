#!/usr/bin/env python3
"""Build a privacy-clean, evidence-backed AER submission ZIP."""

from __future__ import annotations

import csv
import hashlib
import io
import posixpath
import re
import zipfile
from pathlib import Path, PurePosixPath

from validate_server_evidence import EVIDENCE, ROOT, collect_evidence
from validate_submission import check_docx, check_pdf, check_no_placeholders


SUBMISSION = ROOT / "04_제출본"
ZIP_PATH = SUBMISSION / "NEXUS_AER_1차_제출패키지.zip"
PREFIX = PurePosixPath("NEXUS_AER_1차")
FIXED_TIME = (2026, 8, 24, 0, 0, 0)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def sanitize_text(text: str) -> str:
    roots = {
        str(ROOT),
        str(ROOT).replace("\\", "/"),
        str(ROOT).replace("/", "\\"),
    }
    for root in sorted(roots, key=len, reverse=True):
        text = text.replace(root, "<AER_ROOT>")
    text = re.sub(
        r"(?i)\b[A-Z]:[/\\]Users[/\\][^\"\r\n]+",
        "<AER_ROOT>",
        text,
    )

    # Remove server-specific project roots while preserving useful report text.
    text = re.sub(
        r"/home/(?:[^/\s]+/)+nexus_aer_2026",
        "<AER_ROOT>",
        text,
        flags=re.IGNORECASE,
    )
    text = re.sub(r"/home/[^\s,'\")]+", "<SERVER_PATH>", text, flags=re.IGNORECASE)
    text = re.sub(r"(?im)^Hostname\s+.*$", "Hostname                           <REDACTED>", text)
    return text


def assert_privacy_clean(text: str, label: str) -> None:
    checks = {
        "IPv4 address": r"(?<!\d)(?:\d{1,3}\.){3}\d{1,3}(?!\d)",
        "Windows user path": r"(?i)\b[A-Z]:[/\\]Users[/\\]",
        "server home path": r"(?i)/home/",
        "login command": r"(?i)\b(?:ssh|scp)\s+[^\s]+@",
        "email/login token": r"(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b",
    }
    for kind, pattern in checks.items():
        require(re.search(pattern, text) is None, f"{label}: {kind} found")


def zip_info(name: str) -> zipfile.ZipInfo:
    info = zipfile.ZipInfo(name, date_time=FIXED_TIME)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o100644 << 16
    return info


def add_bytes(entries: dict[str, bytes], relative: str, data: bytes) -> None:
    name = str(PREFIX / PurePosixPath(relative))
    require(name not in entries, f"duplicate package entry: {name}")
    entries[name] = data


def add_text(entries: dict[str, bytes], relative: str, text: str, *, sanitize: bool = False) -> None:
    if sanitize:
        text = sanitize_text(text)
    check_no_placeholders(text, relative)
    assert_privacy_clean(text, relative)
    add_bytes(entries, relative, text.encode("utf-8"))


def add_file(entries: dict[str, bytes], source: Path, relative: str, *, sanitize: bool = False) -> None:
    require(source.is_file(), f"missing package input: {source.relative_to(ROOT)}")
    if sanitize:
        text = source.read_text(encoding="utf-8", errors="replace")
        add_text(entries, relative, text, sanitize=True)
    else:
        add_bytes(entries, relative, source.read_bytes())


def csv_text(rows: list[list[object]]) -> str:
    stream = io.StringIO(newline="")
    writer = csv.writer(stream, lineterminator="\n")
    writer.writerows(rows)
    return stream.getvalue()


def evidence_summary(
    evidence: dict[str, object],
    docx_stats: tuple[int, int, int],
    pdf_stats: tuple[int, int],
) -> str:
    ppa = evidence["ppa"]
    rx = evidence["rx"]
    sweep = evidence["sweep"]
    _, table_count, figure_count = docx_stats
    page_count, _ = pdf_stats
    lines = [
        "# NEXUS AER 1차 최종 검증 요약",
        "",
        "검증일: 2026-08-24",
        "",
        "## 자동 검증 결과",
        "",
        "- AMD Vivado 2026.1 XSim: 5개 최종 회귀 PASS",
        "- Cadence Xcelium 23.09-s013: 5개 최종 회귀 PASS",
        "- Cadence Genus 23.14-s090_1: 100 MHz 기준 5개 송신 top 모두 TNS 0, violating path 0",
        "- 주기 재합성 sweep: V1-row-F0/V2-F0 각각 5점, 총 10점 모두 TNS 0, violating path 0",
        f"- 최종 보고서: DOCX {table_count}개 표·{figure_count}개 그림, PDF {page_count}쪽, 전 페이지 렌더 검사 PASS",
        "",
        "## 핵심 기능 결과",
        "",
        "- 고정 우선순위: 지속 요청 512회에서 low 512회, victim 0회",
        "- 라운드로빈: 같은 조건에서 두 요청원 256/256회",
        "- FIFO depth 1/3/4: 총 보유 용량 2/4/5 event, 모든 회귀 PASS",
        "- V2 codec: 39 events -> 45 words, stall 15회, 오류 자극 3회 뒤 정상 복구",
        "- malformed RX: protocol error 9개, 정상 event 8개 복구, stall 4회",
        "- 34-event aggregate: V1-row 272 payload bits, V2 240 payload bits, 11.765% 감소",
        "",
        "## 100 MHz Genus 결과",
        "",
        "| Top | Cells | Area | Setup WNS (ns) | Vectorless power (uW) |",
        "|---|---:|---:|---:|---:|",
    ]
    labels = {
        "aer_v0_top": "V0",
        "aer_v1_top": "V1-flat-F0",
        "aer_v1_fifo_top": "V1-flat-FIFO-D4",
        "aer_v1_row_top": "V1-row-F0",
        "aer_v2_top": "V2-F0",
    }
    for top in labels:
        row = ppa[top]
        lines.append(
            f"| {labels[top]} | {row.cells} | {row.area:.3f} | +{row.wns_ns:.4f} | {row.power_uw:.5f} |"
        )
    lines.extend(
        [
            "",
            f"별도 RX 단독 참고치: {rx.cells} cells, {rx.area:.3f} um^2, setup WNS +{rx.wns_ns:.4f} ns, vectorless {rx.power_uw:.4f} uW. V1-row 대응 RX가 없고 TX/RX 통합 합성이 아니므로 end-to-end 비교값으로 사용하지 않는다.",
        ]
    )
    lines.extend(
        [
            "",
            "## 주기 sweep",
            "",
            "| Period (ns) | Frequency (MHz) | V1-row WNS (ns) | V2 WNS (ns) |",
            "|---:|---:|---:|---:|",
        ]
    )
    periods = {"5p000": 5.0, "4p000": 4.0, "3p500": 3.5, "3p400": 3.4, "3p000": 3.0}
    for key, period in periods.items():
        lines.append(
            f"| {period:.1f} | {1000.0 / period:.1f} | +{sweep[key]['aer_v1_row_top']:.4f} | +{sweep[key]['aer_v2_top']:.4f} |"
        )
    lines.extend(
        [
            "",
            "333.3 MHz는 이번 sweep에서 검증된 최고 통과점이다. 더 짧은 주기의 실패점을 찾지 않았으므로 bounded Fmax나 실리콘 최대주파수로 해석하지 않는다. 제출 기준 동작점은 100 MHz다.",
            "",
            "## 무결성과 경계",
            "",
            f"- 서버 manifest 34개 중 {evidence['manifest_exact']}개가 현재 로컬 파일과 byte-identical이다.",
            "- 유일한 차이는 서버에서 사용하지 않는 Windows 전용 `scripts/run_v1_fifo_xsim.ps1`이다. 현재 버전은 로컬 최종 XSim 회귀에서 depth 1/3/4 모두 PASS했다.",
            "- RTL, testbench, Genus Tcl, Xcelium C-shell 입력은 서버 manifest와 모두 동일하다.",
            "- 주 PPA 비교의 전력은 vectorless, 면적·타이밍은 pre-layout, 경계는 transmitter-only다. RX 단독값은 별도 비대칭 규모 참고치다.",
            "- payload 수치는 valid/ready/control/idle, PHY line coding, cycle 수와 에너지를 포함하지 않는다.",
            "- V1-row-F0와 V2-F0는 FIFO depth 0이다. FIFO depth 1/3/4는 별도 V1-flat 증명이다.",
            "- 운영 서버의 접속정보와 절대 경로가 포함된 원본 로그는 내부 보관하고, 이 제출 ZIP에는 개인정보 제거본만 넣었다.",
            "",
        ]
    )
    return "\n".join(lines)


def add_sources(entries: dict[str, bytes]) -> list[Path]:
    sources: list[Path] = []
    for directory, patterns in (
        (ROOT / "rtl", ("*.v",)),
        (ROOT / "tb", ("*.sv",)),
        (ROOT / "scripts", ("*.ps1", "*.csh", "*.tcl", "*.sdc", "*.xdc")),
    ):
        for pattern in patterns:
            sources.extend(sorted(directory.glob(pattern)))
    for source in sorted(set(sources)):
        relative = source.relative_to(ROOT).as_posix()
        text = source.read_text(encoding="utf-8", errors="strict")
        assert_privacy_clean(text, relative)
        add_file(entries, source, relative)
    return sorted(set(sources))


def add_simulation_evidence(entries: dict[str, bytes]) -> None:
    local_logs = (
        "flat_compare_xsim.log",
        "v1_fifo_xsim.log",
        "v2_codec_xsim.log",
        "rx_malformed_xsim.log",
        "integrated_compare_xsim.log",
        "run_final_regression_xsim_console.txt",
    )
    for name in local_logs:
        add_file(entries, ROOT / "reports" / name, f"reports/{name}", sanitize=True)

    server_logs = (
        "flat_compare_xrun_final.log",
        "v1_fifo_xrun.log",
        "v2_codec_xrun_final.log",
        "rx_malformed_xrun.log",
        "integrated_compare_xrun.log",
        "run_final_regression_xrun_console.txt",
    )
    for name in server_logs:
        add_file(entries, EVIDENCE / name, f"reports/{name}", sanitize=True)


def add_genus_evidence(entries: dict[str, bytes]) -> None:
    tops = ("aer_v0_top", "aer_v1_top", "aer_v1_fifo_top", "aer_v1_row_top", "aer_v2_top")
    full_files = (
        "area.rpt",
        "timing.rpt",
        "qor.rpt",
        "power_vectorless.rpt",
        "check_design.rpt",
        "timing_pass.marker",
    )
    for top in tops:
        base = EVIDENCE / "genus_system" / top / "clock_10p000ns"
        for name in full_files:
            add_file(
                entries,
                base / name,
                f"reports/genus_system/{top}/clock_10p000ns/{name}",
                sanitize=True,
            )
        for name in (f"{top}_mapped.v", f"{top}_mapped.sdc"):
            add_file(
                entries,
                base / name,
                f"reports/genus_system/{top}/clock_10p000ns/{name}",
                sanitize=True,
            )
        metadata = (
            f"top={top}\nclock_ns=10.000\n"
            "library=<APPROVED_45NM_DEMO_LIBERTY>\n"
            "operating_condition=PVT_0P9V_125C (balanced_tree)\n"
            "power_mode=vectorless\nboundary=transmitter_only\n"
        )
        add_text(entries, f"reports/genus_system/{top}/clock_10p000ns/run_metadata.txt", metadata)

    # Compatibility folders for the two directory hyperlinks embedded in the report.
    for top in ("aer_v0_top", "aer_v1_top"):
        base = EVIDENCE / "genus_system" / top / "clock_10p000ns"
        for name in ("area.rpt", "timing.rpt", "qor.rpt", "power_vectorless.rpt", "check_design.rpt"):
            add_file(entries, base / name, f"reports/snu/genus/{top}/{name}", sanitize=True)
        add_text(
            entries,
            f"reports/snu/genus/{top}/README.txt",
            "이 폴더는 보고서의 상대 링크 호환용이며 최종 100 MHz Genus 보고서의 개인정보 제거 사본이다.\n",
        )

    # Standalone V2 receiver evidence referenced by the report's system-scale note.
    rx_base = ROOT / "reports" / "snu" / "genus" / "aer_frame_rx"
    for name in (
        "area.rpt",
        "timing.rpt",
        "qor.rpt",
        "power_vectorless.rpt",
        "check_design.rpt",
        "aer_frame_rx_mapped.v",
        "aer_frame_rx_mapped.sdc",
    ):
        add_file(
            entries,
            rx_base / name,
            f"reports/snu/genus/aer_frame_rx/{name}",
            sanitize=True,
        )

    for top in ("aer_v1_row_top", "aer_v2_top"):
        for clock in ("5p000", "4p000", "3p500", "3p400", "3p000"):
            base = EVIDENCE / "genus_system" / top / f"clock_{clock}ns"
            for name in ("area.rpt", "timing.rpt", "qor.rpt", "power_vectorless.rpt", "check_design.rpt"):
                add_file(
                    entries,
                    base / name,
                    f"reports/fmax_sweep/{top}/clock_{clock}ns/{name}",
                    sanitize=True,
                )


def build_package() -> tuple[int, int, str]:
    docx_stats = check_docx()
    pdf_stats = check_pdf()
    evidence = collect_evidence()
    entries: dict[str, bytes] = {}

    add_file(entries, SUBMISSION / "NEXUS_AER_1차_보고서.pdf", "04_제출본/NEXUS_AER_1차_보고서.pdf")
    add_file(entries, SUBMISSION / "NEXUS_AER_1차_보고서.docx", "04_제출본/NEXUS_AER_1차_보고서.docx")
    add_file(entries, SUBMISSION / "README_재현방법.md", "04_제출본/README_재현방법.md")
    add_file(entries, SUBMISSION / "제출전_체크리스트.md", "04_제출본/제출전_체크리스트.md")

    sources = add_sources(entries)
    add_simulation_evidence(entries)
    add_genus_evidence(entries)

    ppa_rows: list[list[object]] = [["top", "cells", "area", "setup_wns_ns", "tns_ns", "violating_paths", "vectorless_power_uw"]]
    for top, row in evidence["ppa"].items():
        ppa_rows.append([top, row.cells, f"{row.area:.3f}", f"{row.wns_ns:.4f}", "0.0", 0, f"{row.power_uw:.5f}"])
    add_text(entries, "evidence/genus_100mhz.csv", csv_text(ppa_rows))

    sweep_rows: list[list[object]] = [["clock_period_ns", "frequency_mhz", "top", "setup_wns_ns", "tns_ns", "violating_paths", "verdict"]]
    periods = {"5p000": 5.0, "4p000": 4.0, "3p500": 3.5, "3p400": 3.4, "3p000": 3.0}
    for key, period in periods.items():
        for top in ("aer_v1_row_top", "aer_v2_top"):
            sweep_rows.append([f"{period:.1f}", f"{1000.0 / period:.1f}", top, f"{evidence['sweep'][key][top]:.4f}", "0.0", 0, "PASS"])
    add_text(entries, "evidence/frequency_sweep.csv", csv_text(sweep_rows))
    add_text(entries, "evidence/최종검증요약.md", evidence_summary(evidence, docx_stats, pdf_stats))

    current_manifest = []
    for source in sources:
        current_manifest.append(f"{hashlib.sha256(source.read_bytes()).hexdigest()}  {source.relative_to(ROOT).as_posix()}")
    add_text(entries, "evidence/source_sha256_current.txt", "\n".join(current_manifest) + "\n")
    add_file(entries, ROOT / "reports" / "snu_final" / "final_source_sha256_2026-08-24.txt", "evidence/server_source_sha256_original.txt")

    first_read = """NEXUS AER 1차 제출 묶음

1. 먼저 04_제출본/NEXUS_AER_1차_보고서.pdf를 확인하세요.
2. RTL, testbench, 재현 스크립트와 개인정보 제거 검증 로그·Genus 보고서를 함께 포함했습니다.
3. evidence/최종검증요약.md에 핵심 수치, 비교 경계와 source manifest 차이 1건을 설명했습니다.
4. 공식 제출처·파일명·용량·블라인드 규칙은 참가자 전용 공지를 기준으로 최종 확인해야 합니다.
"""
    add_text(entries, "00_먼저읽기.txt", first_read)

    manifest_lines = []
    for name in sorted(entries):
        manifest_lines.append(f"{hashlib.sha256(entries[name]).hexdigest()}  {name}")
    add_text(entries, "PACKAGE_SHA256_MANIFEST.txt", "\n".join(manifest_lines) + "\n")

    docx_bytes = entries[str(PREFIX / "04_제출본/NEXUS_AER_1차_보고서.docx")]
    with zipfile.ZipFile(io.BytesIO(docx_bytes)) as document_archive:
        rels = document_archive.read("word/_rels/document.xml.rels").decode("utf-8")
    external_targets = re.findall(r'Target="([^"]+)"[^>]*TargetMode="External"', rels)
    package_names = set(entries)
    docx_dir = str(PREFIX / "04_제출본")
    for target in external_targets:
        if re.match(r"^[a-z][a-z0-9+.-]*:", target, flags=re.IGNORECASE):
            continue
        resolved = posixpath.normpath(posixpath.join(docx_dir, target.replace("\\", "/")))
        exists = resolved in package_names or any(name.startswith(resolved.rstrip("/") + "/") for name in package_names)
        require(exists, f"packaged DOCX relative link is broken: {target}")

    ZIP_PATH.unlink(missing_ok=True)
    with zipfile.ZipFile(ZIP_PATH, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name in sorted(entries):
            archive.writestr(zip_info(name), entries[name])

    with zipfile.ZipFile(ZIP_PATH) as archive:
        require(archive.testzip() is None, "ZIP CRC test failed")
        names = archive.namelist()
        require(len(names) == len(set(names)), "duplicate ZIP names")
        for name in names:
            posix = PurePosixPath(name)
            require(not posix.is_absolute() and ".." not in posix.parts, f"unsafe ZIP path: {name}")
            if posix.suffix.lower() in {".txt", ".md", ".csv", ".rpt", ".log", ".v", ".sv", ".sdc", ".tcl", ".csh", ".ps1", ".xdc", ".marker"}:
                text = archive.read(name).decode("utf-8", errors="replace")
                assert_privacy_clean(text, name)

    digest = hashlib.sha256(ZIP_PATH.read_bytes()).hexdigest()
    return len(entries), ZIP_PATH.stat().st_size, digest


def main() -> int:
    count, size, digest = build_package()
    print(
        "AER_FINAL_PACKAGE_PASS "
        f"entries={count} bytes={size} sha256={digest} output={ZIP_PATH}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
