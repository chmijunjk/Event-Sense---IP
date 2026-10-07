from __future__ import annotations

import argparse
from pathlib import Path

from eventsense_algorithm import read_rows, run_eventsense


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = PROJECT_ROOT / "data" / "synthetic_sensor_data.csv"
DEFAULT_OUTPUT = PROJECT_ROOT / "data" / "rtl_expected_vectors.txt"


def write_vectors(rows: list[dict[str, int]], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", encoding="ascii", newline="\n") as f:
        for row in rows:
            f.write(
                f"{row['raw']} "
                f"{row['smooth']} "
                f"{row['baseline_est']} "
                f"{row['corrected']} "
                f"{row['event_flag']} "
                f"{row['event_value']}\n"
            )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Export raw and expected EventSense outputs for RTL self-checking."
    )
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--window", type=int, default=4)
    parser.add_argument("--baseline-shift", type=int, default=5)
    parser.add_argument("--freeze-threshold", type=int, default=60)
    parser.add_argument("--event-threshold", type=int, default=90)
    args = parser.parse_args()

    input_rows = read_rows(args.input)
    expected_rows = run_eventsense(
        input_rows,
        window=args.window,
        baseline_shift=args.baseline_shift,
        freeze_threshold=args.freeze_threshold,
        event_threshold=args.event_threshold,
    )
    write_vectors(expected_rows, args.output)
    print(f"Wrote {len(expected_rows)} RTL self-check vectors to {args.output}")


if __name__ == "__main__":
    main()
