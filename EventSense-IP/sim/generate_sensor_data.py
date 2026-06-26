from __future__ import annotations

import argparse
import csv
import math
import random
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = PROJECT_ROOT / "data" / "synthetic_sensor_data.csv"


def shaped_press(sample: int, start: int, end: int, amplitude: float) -> float:
    """Return a smooth press-and-release pulse."""
    if sample < start or sample >= end:
        return 0.0

    length = end - start
    pos = (sample - start) / max(length - 1, 1)
    ramp = 0.20

    if pos < ramp:
        return amplitude * (pos / ramp)
    if pos > 1.0 - ramp:
        return amplitude * ((1.0 - pos) / ramp)
    return amplitude


def generate_rows(samples: int, seed: int) -> list[dict[str, int]]:
    rng = random.Random(seed)
    base = 900.0
    random_walk = 0.0
    events = [
        (150, 270, 430),
        (430, 610, 710),
        (800, 940, 520),
        (1160, 1400, 840),
        (1600, 1740, 380),
    ]
    rows: list[dict[str, int]] = []

    for n in range(samples):
        true_pressure = sum(shaped_press(n, start, end, amp) for start, end, amp in events)

        random_walk += rng.uniform(-0.35, 0.35)
        slow_drift = 32.0 * math.sin(2.0 * math.pi * n / 950.0) + 0.030 * n + random_walk
        noise = rng.gauss(0.0, 11.0)
        spike = rng.choice([-95, 95]) if rng.random() < 0.012 else 0

        ideal_baseline = base + slow_drift
        raw = int(round(ideal_baseline + true_pressure + noise + spike))
        raw = max(0, min(4095, raw))

        rows.append(
            {
                "sample": n,
                "true_pressure": int(round(true_pressure)),
                "ideal_baseline": int(round(ideal_baseline)),
                "raw": raw,
                "drift": int(round(slow_drift)),
                "noise": int(round(noise)),
                "spike": int(spike),
            }
        )

    return rows


def write_csv(rows: list[dict[str, int]], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "sample",
        "true_pressure",
        "ideal_baseline",
        "raw",
        "drift",
        "noise",
        "spike",
    ]
    with output.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate synthetic tactile sensor data.")
    parser.add_argument("--samples", type=int, default=2000)
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    rows = generate_rows(samples=args.samples, seed=args.seed)
    write_csv(rows, args.output)
    print(f"Wrote {len(rows)} samples to {args.output}")


if __name__ == "__main__":
    main()

