"""Generate the combined demo trace using the physics-based FSR chain model.

Output columns are unchanged (sample, true_pressure, ideal_baseline, raw,
drift, noise, spike) so the golden model, plots, RTL vector export and the
MATLAB scripts keep working.

Scenario notes:
- Mounted-sensor use case: a static preload (~0.4 N) sits on the FSR, so the
  no-press operating point is code ~572, and creep/temperature make it drift.
- The demo trace is 2000 samples at 1 kHz (2 s). Real FSR drift acts over
  minutes, so drift time constants are compressed x100 here (documented);
  the drift-realistic case is covered by scenario s1 in run_scenarios.py.
"""

from __future__ import annotations

import argparse
import csv
import random
from pathlib import Path

from fsr_model import (
    DriftParams,
    force_to_code,
    noisy_code,
    preload_force,
)


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = PROJECT_ROOT / "data" / "synthetic_sensor_data.csv"

SAMPLE_RATE_HZ = 1000.0
DEMO_TIME_SCALE = 100.0  # drift time compression for the 2 s demo trace

# Press events: (start_sample, end_sample, force_N). Forces span light touch
# to a firm 2 N press; amplitudes in code follow from the FSR chain model.
EVENTS = [
    (150, 270, 1.00),
    (430, 610, 1.50),
    (800, 940, 0.55),
    (1160, 1400, 2.00),
    (1600, 1740, 0.45),
]

SPIKE_LSB = 95        # EMI/contact transient amplitude
SPIKE_PROB = 0.012


def shaped_press(sample: int, start: int, end: int, force_n: float) -> float:
    """Trapezoidal press profile (20 % rise, 60 % hold, 20 % release)."""
    if sample < start or sample >= end:
        return 0.0
    length = end - start
    pos = (sample - start) / max(length - 1, 1)
    ramp = 0.20
    if pos < ramp:
        return force_n * (pos / ramp)
    if pos > 1.0 - ramp:
        return force_n * ((1.0 - pos) / ramp)
    return force_n


def generate_rows(samples: int, seed: int) -> list[dict[str, int]]:
    rng = random.Random(seed)
    drift = DriftParams(time_scale=DEMO_TIME_SCALE)
    walk = 0.0
    rows: list[dict[str, int]] = []

    for n in range(samples):
        t_s = n / SAMPLE_RATE_HZ
        walk += rng.uniform(-drift.walk_step, drift.walk_step)

        f_pre = preload_force(t_s, walk, drift)
        f_press = sum(shaped_press(n, s, e, f) for s, e, f in EVENTS)
        f_total = f_pre + f_press

        ideal_baseline = force_to_code(f_pre)
        ideal_total = force_to_code(f_total)
        true_pressure = ideal_total - ideal_baseline

        spike = rng.choice([-SPIKE_LSB, SPIKE_LSB]) if rng.random() < SPIKE_PROB else 0
        raw = noisy_code(f_total, rng, spike)
        noise = raw - ideal_total - spike

        rows.append(
            {
                "sample": n,
                "true_pressure": true_pressure,
                "ideal_baseline": ideal_baseline,
                "raw": raw,
                "drift": ideal_baseline - force_to_code(0.40),
                "noise": noise,
                "spike": spike,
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
    parser = argparse.ArgumentParser(
        description="Generate synthetic tactile sensor data (FSR-402 chain model)."
    )
    parser.add_argument("--samples", type=int, default=2000)
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    rows = generate_rows(samples=args.samples, seed=args.seed)
    write_csv(rows, args.output)
    print(f"Wrote {len(rows)} samples to {args.output}")


if __name__ == "__main__":
    main()
