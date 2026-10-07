"""Analyze characterization CSV for drift, repeatability, or contact metrics.

Examples:
  py -3 sim/analyze_characterization.py capture.csv --mode drift
  py -3 sim/analyze_characterization.py capture.csv --mode repeatability --expected 3
  py -3 sim/analyze_characterization.py capture.csv --mode contacts --expected 30
"""

from __future__ import annotations

import argparse
import csv
import statistics
from dataclasses import dataclass
from pathlib import Path

SAMPLE_RATE_HZ = 1000


@dataclass
class Row:
    time_s: float
    sample_index: int
    adc: int
    corrected: int
    event: int
    freeze: int


@dataclass
class Segment:
    start: int
    end: int


def load_csv(path: Path) -> list[Row]:
    rows: list[Row] = []
    with path.open("r", newline="", encoding="utf-8-sig") as f:
        for r in csv.DictReader(f):
            rows.append(
                Row(
                    time_s=float(r["time_s"]),
                    sample_index=int(r["sample_index"]),
                    adc=int(r["adc_lsb"]),
                    corrected=int(r["corrected_lsb"]),
                    event=int(r["event_flag"]),
                    freeze=int(r["freeze_flag"]),
                )
            )
    if not rows:
        raise SystemExit("CSV contains no samples")
    return rows


def segment_signal(
    values: list[int], press_threshold: int, release_threshold: int, confirm: int
) -> list[Segment]:
    segments: list[Segment] = []
    active = False
    above = 0
    below = 0
    start = 0
    for i, value in enumerate(values):
        if not active:
            above = above + 1 if value >= press_threshold else 0
            if above >= confirm:
                start = i - confirm + 1
                active = True
                below = 0
        else:
            below = below + 1 if value <= release_threshold else 0
            if below >= confirm:
                end = i - confirm + 1
                segments.append(Segment(start, end))
                active = False
                above = 0
    if active:
        segments.append(Segment(start, len(values) - 1))
    return segments


def overlap(a: Segment, b: Segment) -> bool:
    return a.start <= b.end and b.start <= a.end


def analyze_contacts(rows: list[Row], expected: int | None, press: int, release: int, confirm: int) -> None:
    baseline_rows = [r.adc for r in rows if r.time_s <= 3.0]
    baseline = statistics.median(baseline_rows)
    raw_delta = [int(r.adc - baseline) for r in rows]
    corrected = [r.corrected for r in rows]
    reference = segment_signal(raw_delta, press, release, confirm)
    detected = segment_signal(corrected, press, release, confirm)

    matches: list[tuple[Segment, Segment]] = []
    used: set[int] = set()
    for ref in reference:
        candidates = [
            (idx, det) for idx, det in enumerate(detected) if idx not in used and overlap(ref, det)
        ]
        if candidates:
            idx, det = min(candidates, key=lambda pair: abs(pair[1].start - ref.start))
            used.add(idx)
            matches.append((ref, det))

    missed = len(reference) - len(matches)
    false = len(detected) - len(used)
    press_latencies = [
        (rows[det.start].sample_index - rows[ref.start].sample_index) / SAMPLE_RATE_HZ * 1000
        for ref, det in matches
    ]
    release_latencies = [
        (rows[det.end].sample_index - rows[ref.end].sample_index) / SAMPLE_RATE_HZ * 1000
        for ref, det in matches
    ]

    print(f"BASELINE_ADC={baseline:.1f}")
    print(f"REFERENCE_CONTACTS={len(reference)} DETECTED_CONTACTS={len(detected)}")
    print(f"MISSED_CONTACTS={missed} FALSE_CONTACTS={false}")
    print(f"LEGACY_DELTA_EVENTS={sum(r.event for r in rows)}")
    if expected is not None:
        print(f"EXPECTED_MANUAL_CONTACTS={expected} MANUAL_COUNT_ERROR={len(reference)-expected}")
    if press_latencies:
        print(
            "PRESS_LATENCY_MS "
            f"mean={statistics.mean(press_latencies):.3f} "
            f"max={max(press_latencies):.3f}"
        )
        print(
            "RELEASE_LATENCY_MS "
            f"mean={statistics.mean(release_latencies):.3f} "
            f"max={max(release_latencies):.3f}"
        )


def window_values(rows: list[Row], center_s: float, half_width_s: float = 0.5) -> list[int]:
    return [r.adc for r in rows if center_s - half_width_s <= r.time_s <= center_s + half_width_s]


def analyze_drift(rows: list[Row], press: int, release: int, confirm: int) -> None:
    baseline = statistics.median(r.adc for r in rows if r.time_s <= 3.0)
    raw_delta = [int(r.adc - baseline) for r in rows]
    segments = segment_signal(raw_delta, press, release, confirm)
    if not segments:
        raise SystemExit("No sustained load found; start capture unloaded, then place the weight")
    load = max(segments, key=lambda s: s.end - s.start)
    onset_s = rows[load.start].time_s
    points = [5, 10, 20, 30, 60, 600]
    results: list[tuple[int, float, float]] = []
    for relative_s in points:
        values = window_values(rows, onset_s + relative_s)
        if len(values) >= 10:
            results.append(
                (
                    relative_s,
                    statistics.mean(values),
                    statistics.stdev(values) if len(values) > 1 else 0.0,
                )
            )

    print(f"BASELINE_ADC={baseline:.1f} LOAD_ONSET_S={onset_s:.3f}")
    if not results:
        raise SystemExit("Capture is too short for a 5-second drift point")
    reference_mean = results[0][1]
    print("TIME_AFTER_LOAD_S,ADC_MEAN,ADC_SD,DRIFT_LSB,DRIFT_PERCENT")
    for relative_s, mean, sd in results:
        drift = mean - reference_mean
        percent = 100.0 * drift / reference_mean if reference_mean else 0.0
        print(f"{relative_s},{mean:.3f},{sd:.3f},{drift:.3f},{percent:.4f}")


def analyze_repeatability(rows: list[Row], expected: int) -> None:
    """Compare the settled final 5 s of repeated, manually applied loads."""
    baseline = statistics.median(r.adc for r in rows if r.time_s <= 3.0)
    deltas = [max(0, int(r.adc - baseline)) for r in rows]
    sorted_deltas = sorted(deltas)
    p95 = sorted_deltas[int(0.95 * (len(sorted_deltas) - 1))]
    press = max(90, int(p95 * 0.25))
    release = max(45, press // 2)

    # A 0.25 s confirmation rejects placement bounce and brief hand contact.
    candidates = segment_signal(deltas, press, release, SAMPLE_RATE_HZ // 4)
    candidates = [
        s for s in candidates
        if (rows[s.end].sample_index - rows[s.start].sample_index) >= 5 * SAMPLE_RATE_HZ
    ]
    if len(candidates) < expected:
        raise SystemExit(
            f"Only {len(candidates)} sustained loads found; expected {expected} "
            f"(automatic thresholds {press}/{release} LSB)"
        )

    # Keep the longest physical load intervals, then restore chronological order.
    loads = sorted(
        sorted(candidates, key=lambda s: s.end - s.start, reverse=True)[:expected],
        key=lambda s: s.start,
    )
    settled_means: list[float] = []
    print(f"BASELINE_ADC={baseline:.1f} AUTO_PRESS_TH={press} AUTO_RELEASE_TH={release}")
    print("REPEAT,START_S,DURATION_S,SETTLED_ADC_MEAN,SETTLED_ADC_SD,MIN,MAX")
    for index, load in enumerate(loads, start=1):
        start_sample = rows[load.start].sample_index
        end_sample = rows[load.end].sample_index
        duration_s = (end_sample - start_sample) / SAMPLE_RATE_HZ
        # Exclude placement/release transients and compare the final settled 5 s.
        window_end = end_sample - int(0.5 * SAMPLE_RATE_HZ)
        window_start = max(start_sample + 5 * SAMPLE_RATE_HZ, window_end - 5 * SAMPLE_RATE_HZ)
        values = [
            r.adc for r in rows
            if window_start <= r.sample_index <= window_end
        ]
        mean = statistics.mean(values)
        sd = statistics.stdev(values) if len(values) > 1 else 0.0
        settled_means.append(mean)
        print(
            f"R{index},{rows[load.start].time_s:.3f},{duration_s:.3f},"
            f"{mean:.3f},{sd:.3f},{min(values)},{max(values)}"
        )

    repeat_mean = statistics.mean(settled_means)
    repeat_sd = statistics.stdev(settled_means) if len(settled_means) > 1 else 0.0
    cv = 100.0 * repeat_sd / repeat_mean if repeat_mean else 0.0
    span = 100.0 * (max(settled_means) - min(settled_means)) / repeat_mean if repeat_mean else 0.0
    print(
        f"REPEAT_MEAN={repeat_mean:.3f} REPEAT_SD={repeat_sd:.3f} "
        f"CV_PERCENT={cv:.3f} SPAN_PERCENT={span:.3f}"
    )


def analyze_calibration(rows: list[Row], windows_text: str) -> None:
    """Extract settled loading/unloading plateaus from one calibration cycle."""
    labels = ("50_up", "100_up", "150_up", "160", "150_down", "100_down", "50_down")
    parts = windows_text.split(",")
    if len(parts) != len(labels):
        raise SystemExit("--windows needs seven start:end ranges in seconds")

    results: dict[str, tuple[float, float]] = {}
    print("STAGE,START_S,END_S,ADC_MEAN,ADC_SD,MIN,MAX")
    for label, part in zip(labels, parts):
        try:
            start_s, end_s = (float(value) for value in part.split(":", 1))
        except ValueError as exc:
            raise SystemExit(f"Invalid calibration window: {part}") from exc
        values = [r.adc for r in rows if start_s <= r.time_s < end_s]
        if len(values) < 10:
            raise SystemExit(f"Calibration window {part} contains too few samples")
        mean = statistics.mean(values)
        sd = statistics.stdev(values) if len(values) > 1 else 0.0
        results[label] = (mean, sd)
        print(f"{label},{start_s:.3f},{end_s:.3f},{mean:.3f},{sd:.3f},{min(values)},{max(values)}")

    print("MASS_G,UP_ADC,DOWN_ADC,HYSTERESIS_LSB,HYSTERESIS_PERCENT")
    for mass in (50, 100, 150):
        up = results[f"{mass}_up"][0]
        down = results[f"{mass}_down"][0]
        delta = down - up
        midpoint = (up + down) / 2.0
        percent = 100.0 * delta / midpoint if midpoint else 0.0
        print(f"{mass},{up:.3f},{down:.3f},{delta:.3f},{percent:.3f}")


def main() -> None:
    ap = argparse.ArgumentParser(description="Analyze EventSense characterization CSV")
    ap.add_argument("csv_file", type=Path)
    ap.add_argument(
        "--mode", choices=("contacts", "drift", "repeatability", "calibration"), required=True
    )
    ap.add_argument("--expected", type=int, help="manual contact count")
    ap.add_argument("--press-threshold", type=int, default=90)
    ap.add_argument("--release-threshold", type=int, default=45)
    ap.add_argument("--confirm-samples", type=int, default=3)
    ap.add_argument(
        "--windows",
        help="seven calibration windows: 50up,100up,150up,160,150down,100down,50down",
    )
    args = ap.parse_args()

    rows = load_csv(args.csv_file)
    if args.mode == "contacts":
        analyze_contacts(
            rows,
            args.expected,
            args.press_threshold,
            args.release_threshold,
            args.confirm_samples,
        )
    elif args.mode == "drift":
        analyze_drift(rows, args.press_threshold, args.release_threshold, args.confirm_samples)
    elif args.mode == "repeatability":
        analyze_repeatability(rows, args.expected or 3)
    else:
        if not args.windows:
            raise SystemExit("--mode calibration requires --windows")
        analyze_calibration(rows, args.windows)


if __name__ == "__main__":
    main()
