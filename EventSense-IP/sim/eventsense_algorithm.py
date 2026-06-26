from __future__ import annotations

import argparse
import csv
import json
from collections import deque
from math import sqrt
from pathlib import Path
from statistics import mean


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = PROJECT_ROOT / "data" / "synthetic_sensor_data.csv"
DEFAULT_OUTPUT = PROJECT_ROOT / "data" / "processed_sensor_data.csv"
DEFAULT_METRICS = PROJECT_ROOT / "report" / "performance_metrics.json"
DEFAULT_METRICS_MD = PROJECT_ROOT / "report" / "performance_metrics.md"


def read_rows(path: Path) -> list[dict[str, int]]:
    with path.open("r", newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        return [{key: int(value) for key, value in row.items()} for row in reader]


def moving_average(buffer: deque[int]) -> int:
    return sum(buffer) // len(buffer)


def run_eventsense(
    rows: list[dict[str, int]],
    window: int = 4,
    baseline_shift: int = 5,
    freeze_threshold: int = 60,
    event_threshold: int = 90,
) -> list[dict[str, int]]:
    if not rows:
        return []

    samples = deque([rows[0]["raw"]] * window, maxlen=window)
    baseline = rows[0]["raw"]
    last_event_value = 0
    processed: list[dict[str, int]] = []

    for row in rows:
        raw = row["raw"]
        samples.append(raw)
        smooth = moving_average(samples)

        diff_before_update = smooth - baseline
        freeze_baseline = abs(diff_before_update) > freeze_threshold

        if not freeze_baseline:
            baseline += diff_before_update >> baseline_shift

        corrected = smooth - baseline
        event_flag = 1 if abs(corrected - last_event_value) >= event_threshold else 0

        if event_flag:
            last_event_value = corrected

        out = dict(row)
        out.update(
            {
                "smooth": smooth,
                "baseline_est": baseline,
                "corrected": corrected,
                "event_flag": event_flag,
                "event_value": corrected if event_flag else last_event_value,
            }
        )
        processed.append(out)

    return processed


def rmse(values: list[float]) -> float:
    if not values:
        return 0.0
    return sqrt(mean([v * v for v in values]))


def variance(values: list[float]) -> float:
    if len(values) < 2:
        return 0.0
    m = mean(values)
    return mean([(v - m) * (v - m) for v in values])


def calculate_metrics(processed: list[dict[str, int]]) -> dict[str, float]:
    if not processed:
        return {}

    initial_baseline = processed[0]["raw"]
    raw_pressure = [row["raw"] - initial_baseline for row in processed]
    corrected = [row["corrected"] for row in processed]
    true_pressure = [row["true_pressure"] for row in processed]

    raw_error = [raw_pressure[i] - true_pressure[i] for i in range(len(processed))]
    corrected_error = [corrected[i] - true_pressure[i] for i in range(len(processed))]

    zero_rows = [row for row in processed if row["true_pressure"] == 0]
    raw_zero = [row["raw"] - initial_baseline for row in zero_rows]
    corrected_zero = [row["corrected"] for row in zero_rows]

    baseline_abs_error = [
        abs(row["baseline_est"] - row["ideal_baseline"]) for row in processed
    ]
    event_count = sum(row["event_flag"] for row in processed)
    total = len(processed)

    raw_rmse = rmse(raw_error)
    corrected_rmse = rmse(corrected_error)
    raw_noise_var = variance(raw_zero)
    corrected_noise_var = variance(corrected_zero)

    return {
        "samples": total,
        "event_count": event_count,
        "event_compression_ratio_percent": 100.0 * (1.0 - event_count / total),
        "raw_rmse": raw_rmse,
        "corrected_rmse": corrected_rmse,
        "rmse_reduction_percent": 100.0 * (1.0 - corrected_rmse / raw_rmse),
        "baseline_mean_abs_error": mean(baseline_abs_error),
        "raw_zero_pressure_variance": raw_noise_var,
        "corrected_zero_pressure_variance": corrected_noise_var,
        "noise_variance_reduction_percent": 100.0
        * (1.0 - corrected_noise_var / raw_noise_var),
    }


def write_processed(rows: list[dict[str, int]], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "sample",
        "true_pressure",
        "ideal_baseline",
        "raw",
        "drift",
        "noise",
        "spike",
        "smooth",
        "baseline_est",
        "corrected",
        "event_flag",
        "event_value",
    ]
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def write_metrics(metrics: dict[str, float], json_path: Path, md_path: Path) -> None:
    json_path.parent.mkdir(parents=True, exist_ok=True)
    with json_path.open("w", encoding="utf-8") as f:
        json.dump(metrics, f, indent=2)

    lines = [
        "# Performance Metrics",
        "",
        "| Metric | Value |",
        "| --- | ---: |",
    ]
    for key, value in metrics.items():
        if isinstance(value, float):
            lines.append(f"| {key} | {value:.3f} |")
        else:
            lines.append(f"| {key} | {value} |")
    md_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Run EventSense-IP software model.")
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--metrics", type=Path, default=DEFAULT_METRICS)
    parser.add_argument("--metrics-md", type=Path, default=DEFAULT_METRICS_MD)
    parser.add_argument("--window", type=int, default=4)
    parser.add_argument("--baseline-shift", type=int, default=5)
    parser.add_argument("--freeze-threshold", type=int, default=60)
    parser.add_argument("--event-threshold", type=int, default=90)
    args = parser.parse_args()

    rows = read_rows(args.input)
    processed = run_eventsense(
        rows,
        window=args.window,
        baseline_shift=args.baseline_shift,
        freeze_threshold=args.freeze_threshold,
        event_threshold=args.event_threshold,
    )
    metrics = calculate_metrics(processed)

    write_processed(processed, args.output)
    write_metrics(metrics, args.metrics, args.metrics_md)

    print(f"Wrote processed data to {args.output}")
    print(f"Wrote metrics to {args.metrics}")
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()

