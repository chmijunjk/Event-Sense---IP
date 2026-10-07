#!/usr/bin/env python3
"""Validate downloaded Xcelium/Genus evidence against report claims."""

from __future__ import annotations

import hashlib
import re
import sys
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "reports" / "snu_final" / "extracted" / "reports"
SERVER_MANIFEST = ROOT / "reports" / "snu_final" / "final_source_sha256_2026-08-24.txt"


@dataclass(frozen=True)
class PpaRow:
    cells: int
    area: float
    wns_ns: float
    power_uw: float


EXPECTED_100MHZ = {
    "aer_v0_top": PpaRow(800, 1095.084, 5.0309, 7.63186),
    "aer_v1_top": PpaRow(1709, 2512.674, 3.9022, 31.8016),
    "aer_v1_fifo_top": PpaRow(1819, 2899.476, 3.9022, 44.1370),
    "aer_v1_row_top": PpaRow(851, 1438.794, 5.6674, 19.9171),
    "aer_v2_top": PpaRow(894, 1483.938, 5.6824, 20.1652),
}

EXPECTED_RX = PpaRow(209, 519.840, 6.1536, 13.6782)
RX_EVIDENCE = ROOT / "reports" / "snu" / "genus" / "aer_frame_rx"

EXPECTED_SWEEP_NS = {
    "5p000": {"aer_v1_row_top": 1.2180, "aer_v2_top": 1.2180},
    "4p000": {"aer_v1_row_top": 0.2792, "aer_v2_top": 0.2792},
    "3p500": {"aer_v1_row_top": 0.0098, "aer_v2_top": 0.0098},
    "3p400": {"aer_v1_row_top": 0.0059, "aer_v2_top": 0.0059},
    "3p000": {"aer_v1_row_top": 0.0000, "aer_v2_top": 0.0004},
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def read_text(path: Path) -> str:
    require(path.is_file(), f"missing evidence file: {path.relative_to(ROOT)}")
    return path.read_text(encoding="utf-8", errors="replace")


def close(actual: float, expected: float, tolerance: float = 0.00011) -> bool:
    return abs(actual - expected) <= tolerance


def parse_qor(path: Path) -> tuple[float, float, int, int, float]:
    text = read_text(path)
    period_match = re.search(
        r"Clock\s+Period\s*\n-+\s*\nclk\s+([0-9.]+)", text
    )
    require(period_match is not None, f"period not found in {path}")
    timing_rows = re.findall(
        r"^clk\s+([+-]?[0-9.]+)\s+([+-]?[0-9.]+)\s+([0-9]+)\s*$",
        text,
        flags=re.MULTILINE,
    )
    require(timing_rows, f"timing row not found in {path}")
    wns_ps, tns_ps, violating = timing_rows[-1]
    cells_match = re.search(r"Leaf Instance Count\s+([0-9]+)", text)
    area_match = re.search(r"^Cell Area\s+([0-9.]+)\s*$", text, flags=re.MULTILINE)
    require(cells_match is not None and area_match is not None, f"PPA row missing in {path}")
    return (
        float(period_match.group(1)) / 1000.0,
        float(wns_ps) / 1000.0,
        int(float(tns_ps)),
        int(violating),
        float(area_match.group(1)),
    )


def parse_power_uw(path: Path) -> float:
    text = read_text(path)
    match = re.search(
        r"^\s*Subtotal\s+\S+\s+\S+\s+\S+\s+([0-9.eE+-]+)\s+",
        text,
        flags=re.MULTILINE,
    )
    require(match is not None, f"power subtotal not found in {path}")
    return float(match.group(1)) * 1e6


def validate_functional_logs() -> None:
    local_markers = {
        "flat_compare_xsim.log": [
            "STARVATION_EVIDENCE fixed(low=512 victim=0) rr(low=256 victim=256)",
            "AER_FLAT_COMPARE_PASS",
        ],
        "v1_fifo_xsim.log": [
            "AER_V1_FIFO_PASS depth=1",
            "AER_V1_FIFO_PASS depth=3",
            "AER_V1_FIFO_PASS depth=4",
        ],
        "v2_codec_xsim.log": ["AER_CODEC_TEST_PASS events=39 words=45 stalls=15 errors=3"],
        "rx_malformed_xsim.log": ["AER_RX_MALFORMED_PASS errors=9 events=8 stalls=4"],
        "integrated_compare_xsim.log": [
            "AGGREGATE_RESULT events=34 v1_words=34 v1_payload_bits=272 v2_words=40 v2_payload_bits=240",
            "ROW_RR_PASS sequence=0,4,8,15,0,4,8,15",
            "AER_INTEGRATED_COMPARE_PASS",
        ],
    }
    for name, markers in local_markers.items():
        text = read_text(ROOT / "reports" / name)
        for marker in markers:
            require(marker in text, f"XSim marker missing in {name}: {marker}")

    xsim_console = read_text(ROOT / "reports" / "run_final_regression_xsim_console.txt")
    require(
        xsim_console.count("AER_FINAL_XSIM_PASS cases=5") == 1,
        "XSim final regression marker missing or duplicated",
    )

    xrun_console = read_text(EVIDENCE / "run_final_regression_xrun_console.txt")
    for marker in (
        "AER_FINAL_XRUN_PASS cases=5",
        "STARVATION_EVIDENCE fixed(low=512 victim=0) rr(low=256 victim=256)",
        "AGGREGATE_RESULT events=34 v1_words=34 v1_payload_bits=272 v2_words=40 v2_payload_bits=240",
    ):
        require(marker in xrun_console, f"Xcelium marker missing: {marker}")


def validate_ppa() -> dict[str, PpaRow]:
    actual: dict[str, PpaRow] = {}
    for top, expected in EXPECTED_100MHZ.items():
        base = EVIDENCE / "genus_system" / top / "clock_10p000ns"
        period_ns, wns_ns, tns, violating, area = parse_qor(base / "qor.rpt")
        power_uw = parse_power_uw(base / "power_vectorless.rpt")
        cells_match = re.search(
            r"Leaf Instance Count\s+([0-9]+)", read_text(base / "qor.rpt")
        )
        require(cells_match is not None, f"cell count missing for {top}")
        cells = int(cells_match.group(1))
        require(close(period_ns, 10.0), f"{top}: expected 10 ns, got {period_ns}")
        require(tns == 0 and violating == 0, f"{top}: timing violations found")
        require(cells == expected.cells, f"{top}: cells {cells} != {expected.cells}")
        require(close(area, expected.area), f"{top}: area {area} != {expected.area}")
        require(close(wns_ns, expected.wns_ns), f"{top}: WNS {wns_ns} != {expected.wns_ns}")
        require(close(power_uw, expected.power_uw, 0.00011), f"{top}: power {power_uw} != {expected.power_uw}")
        require((base / "timing_pass.marker").is_file(), f"{top}: timing pass marker missing")
        actual[top] = PpaRow(cells, area, wns_ns, power_uw)

    console = read_text(EVIDENCE / "run_system_genus_console.txt")
    require("AER_SYSTEM_GENUS_PASS clock_ns=10.0" in console, "Genus final marker missing")
    return actual


def validate_rx() -> PpaRow:
    qor_path = RX_EVIDENCE / "qor.rpt"
    period_ns, wns_ns, tns, violating, area = parse_qor(qor_path)
    power_uw = parse_power_uw(RX_EVIDENCE / "power_vectorless.rpt")
    cells_match = re.search(r"Leaf Instance Count\s+([0-9]+)", read_text(qor_path))
    require(cells_match is not None, "aer_frame_rx: cell count missing")
    cells = int(cells_match.group(1))
    require(close(period_ns, 10.0), f"aer_frame_rx: expected 10 ns, got {period_ns}")
    require(tns == 0 and violating == 0, "aer_frame_rx: timing violations found")
    require(cells == EXPECTED_RX.cells, f"aer_frame_rx: cells {cells} != {EXPECTED_RX.cells}")
    require(close(area, EXPECTED_RX.area), f"aer_frame_rx: area {area} != {EXPECTED_RX.area}")
    require(close(wns_ns, EXPECTED_RX.wns_ns), f"aer_frame_rx: WNS {wns_ns} != {EXPECTED_RX.wns_ns}")
    require(close(power_uw, EXPECTED_RX.power_uw, 0.00011), f"aer_frame_rx: power {power_uw} != {EXPECTED_RX.power_uw}")
    return PpaRow(cells, area, wns_ns, power_uw)


def validate_sweep() -> dict[str, dict[str, float]]:
    actual: dict[str, dict[str, float]] = {}
    for clock_key, expected_by_top in EXPECTED_SWEEP_NS.items():
        actual[clock_key] = {}
        expected_period = float(clock_key.replace("p", "."))
        for top, expected_wns in expected_by_top.items():
            base = EVIDENCE / "genus_system" / top / f"clock_{clock_key}ns"
            period_ns, wns_ns, tns, violating, _ = parse_qor(base / "qor.rpt")
            require(close(period_ns, expected_period), f"{top}/{clock_key}: period mismatch")
            require(tns == 0 and violating == 0, f"{top}/{clock_key}: timing violations found")
            require(close(wns_ns, expected_wns), f"{top}/{clock_key}: WNS {wns_ns} != {expected_wns}")
            actual[clock_key][top] = wns_ns
    return actual


def validate_server_manifest() -> tuple[int, int, list[str]]:
    text = read_text(SERVER_MANIFEST)
    entries: list[tuple[str, str]] = []
    for line in text.splitlines():
        if not line.strip():
            continue
        match = re.fullmatch(r"([0-9a-f]{64})\s+(.+)", line.strip())
        require(match is not None, f"malformed manifest line: {line!r}")
        entries.append((match.group(1), match.group(2)))

    mismatches: list[str] = []
    for expected, relative in entries:
        target = ROOT / Path(relative)
        require(target.is_file(), f"manifest source missing: {relative}")
        actual = hashlib.sha256(target.read_bytes()).hexdigest()
        if actual != expected:
            mismatches.append(relative)

    # The sole accepted delta is a Windows-only XSim launcher updated locally;
    # it is not consumed by server Xcelium or Genus. RTL, TB, C-shell and Tcl
    # inputs must all remain byte-identical to the server manifest.
    allowed = ["scripts/run_v1_fifo_xsim.ps1"]
    require(mismatches == allowed, f"unexpected server-manifest delta(s): {mismatches}")
    return len(entries), len(entries) - len(mismatches), mismatches


def collect_evidence() -> dict[str, object]:
    require(EVIDENCE.is_dir(), "downloaded server evidence is not extracted")
    validate_functional_logs()
    ppa = validate_ppa()
    rx = validate_rx()
    sweep = validate_sweep()
    manifest_total, manifest_exact, manifest_deltas = validate_server_manifest()
    return {
        "ppa": ppa,
        "rx": rx,
        "sweep": sweep,
        "manifest_total": manifest_total,
        "manifest_exact": manifest_exact,
        "manifest_deltas": manifest_deltas,
    }


def main() -> int:
    evidence = collect_evidence()
    print(
        "AER_SERVER_EVIDENCE_VALIDATION_PASS "
        f"xsim_cases=5 xrun_cases=5 genus_tops={len(evidence['ppa'])} "
        "rx_tops=1 "
        f"sweep_points={len(evidence['sweep']) * 2} "
        f"manifest_exact={evidence['manifest_exact']}/{evidence['manifest_total']} "
        "allowed_delta=windows_xsim_launcher"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"AER_SERVER_EVIDENCE_VALIDATION_FAIL {exc}", file=sys.stderr)
        raise
