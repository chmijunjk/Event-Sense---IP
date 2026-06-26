from __future__ import annotations

from pathlib import Path

from eventsense_algorithm import read_rows, run_eventsense


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = PROJECT_ROOT / "data" / "synthetic_sensor_data.csv"


def emulate_rtl(rows: list[dict[str, int]]) -> list[dict[str, int]]:
    ma_initialized = False
    d0 = 0
    d1 = 0
    d2 = 0

    baseline_initialized = False
    baseline = 0
    last_event_value = 0

    processed: list[dict[str, int]] = []

    for row in rows:
        raw = row["raw"] & 0x0FFF

        if not ma_initialized:
            ma_initialized = True
            d0 = raw
            d1 = raw
            d2 = raw
            smooth = raw
        else:
            smooth = (raw + d0 + d1 + d2) >> 2
            d2 = d1
            d1 = d0
            d0 = raw

        if not baseline_initialized:
            baseline_initialized = True
            baseline = smooth
            corrected = 0
        else:
            diff = smooth - baseline
            if abs(diff) <= 60:
                baseline += diff >> 5
            corrected = smooth - baseline

        delta = corrected - last_event_value
        event_flag = 1 if abs(delta) >= 90 else 0
        if event_flag:
            last_event_value = corrected

        out = dict(row)
        out.update(
            {
                "smooth": smooth,
                "baseline_est": baseline,
                "corrected": corrected,
                "event_flag": event_flag,
                "event_value": last_event_value,
            }
        )
        processed.append(out)

    return processed


def main() -> None:
    rows = read_rows(DEFAULT_INPUT)
    reference = run_eventsense(rows)
    rtl = emulate_rtl(rows)

    keys = ["smooth", "baseline_est", "corrected", "event_flag", "event_value"]
    mismatches: list[str] = []

    for index, (ref_row, rtl_row) in enumerate(zip(reference, rtl)):
        for key in keys:
            if ref_row[key] != rtl_row[key]:
                mismatches.append(
                    f"sample={index} key={key} reference={ref_row[key]} rtl={rtl_row[key]}"
                )
                break
        if len(mismatches) >= 10:
            break

    if mismatches:
        print("RTL warm-up verification failed.")
        print("\n".join(mismatches))
        raise SystemExit(1)

    print("RTL warm-up verification passed.")
    print(f"checked_samples={len(rows)}")
    print(f"initial_baseline={rtl[0]['baseline_est']}")
    print(f"event_count={sum(row['event_flag'] for row in rtl)}")


if __name__ == "__main__":
    main()

