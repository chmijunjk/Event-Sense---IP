"""Scenario-based verification suite for the EventSense algorithm.

Each scenario targets one behavior with explicit pass criteria, replacing the
single random trace as the only evidence. Scenario CSVs land in
data/scenarios/ (not tracked); the result table is written to
report/검증기록/시나리오_검증_결과.md.

Scenarios:
  s1_drift_only   real-time creep/ambient drift, no press  -> no false events
  s2_taps         five short 1.2 N taps                    -> every tap + release caught
  s3_long_press   8 s sustained 1.5 N press                -> freeze prevents absorption
  s4_slow_ramp    30 s slow ramp to 2.4 N                  -> documented limitation
  s5_spike_noise  5 % spike rate, 2x electrical noise      -> no false events
"""

from __future__ import annotations

import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from eventsense_algorithm import run_eventsense  # noqa: E402
from fsr_model import (  # noqa: E402
    DriftParams,
    force_to_code,
    noisy_code,
    preload_force,
)

PROJECT_ROOT = Path(__file__).resolve().parents[1]
SCENARIO_DIR = PROJECT_ROOT / "data" / "scenarios"
REPORT_PATH = PROJECT_ROOT / "report" / "검증기록" / "시나리오_검증_결과.md"

FREEZE_TH = 60
EVENT_TH = 90
EMA_SHIFT = 5
EMA_TAU_SAMPLES = 1 << EMA_SHIFT  # 32


def make_rows(
    samples: int,
    fs_hz: float,
    press_fn,
    seed: int,
    time_scale: float = 1.0,
    spike_prob: float = 0.012,
    spike_lsb: int = 95,
    elec_noise_scale: float = 1.0,
) -> list[dict[str, int]]:
    import fsr_model

    rng = random.Random(seed)
    drift = DriftParams(time_scale=time_scale)
    walk = 0.0
    rows = []
    saved_noise = fsr_model.ELECTRICAL_NOISE_LSB
    fsr_model.ELECTRICAL_NOISE_LSB = saved_noise * elec_noise_scale
    try:
        for n in range(samples):
            t_s = n / fs_hz
            walk += rng.uniform(-drift.walk_step, drift.walk_step)
            f_pre = preload_force(t_s, walk, drift)
            f_press = press_fn(t_s)
            f_total = f_pre + f_press

            ideal_baseline = force_to_code(f_pre)
            ideal_total = force_to_code(f_total)
            spike = rng.choice([-spike_lsb, spike_lsb]) if rng.random() < spike_prob else 0
            raw = noisy_code(f_total, rng, spike)

            rows.append(
                {
                    "sample": n,
                    "true_pressure": ideal_total - ideal_baseline,
                    "ideal_baseline": ideal_baseline,
                    "raw": raw,
                    "drift": ideal_baseline - force_to_code(0.40),
                    "noise": raw - ideal_total - spike,
                    "spike": spike,
                }
            )
    finally:
        fsr_model.ELECTRICAL_NOISE_LSB = saved_noise
    return rows


def write_csv(rows: list[dict[str, int]], path: Path) -> None:
    import csv

    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)


def events_in(processed, start_s: float, end_s: float, fs: float) -> int:
    lo, hi = int(start_s * fs), int(end_s * fs)
    return sum(r["event_flag"] for r in processed[lo:hi])


def mean_abs_baseline_error(processed) -> float:
    return sum(abs(r["baseline_est"] - r["ideal_baseline"]) for r in processed) / len(processed)


def run_all() -> list[dict]:
    results = []

    # ---- s1: real-time drift only, 60 s @ 100 Hz ----
    fs = 100.0
    rows = make_rows(6000, fs, lambda t: 0.0, seed=11, time_scale=1.0)
    write_csv(rows, SCENARIO_DIR / "s1_drift_only.csv")
    p = run_eventsense(rows)
    ev = sum(r["event_flag"] for r in p)
    mae = mean_abs_baseline_error(p)
    results.append(
        {
            "id": "s1_drift_only",
            "desc": "실시간 드리프트만 60 s @100 Hz (creep +5 %/decade, 주변온도 ±5 %)",
            "criteria": "오검출 이벤트 0건, 기준선 MAE < 25 LSB (정수 EMA 고유 바이어스 ~16 LSB 포함)",
            "measured": f"이벤트 {ev}건, 기준선 MAE {mae:.1f} LSB",
            "pass": ev == 0 and mae < 25.0,
        }
    )

    # ---- s2: five short taps @ 1 kHz ----
    fs = 1000.0
    taps = [(0.5, 0.65), (1.3, 1.45), (2.1, 2.25), (2.9, 3.05), (3.7, 3.85)]

    def tap_force(t: float) -> float:
        for s, e in taps:
            if s <= t < e:
                return 1.2
        return 0.0

    rows = make_rows(4000, fs, tap_force, seed=12)
    write_csv(rows, SCENARIO_DIR / "s2_taps.csv")
    p = run_eventsense(rows)
    press_hits = sum(1 for s, e in taps if events_in(p, s, e, fs) >= 1)
    release_hits = sum(1 for s, e in taps if events_in(p, e, e + 0.1, fs) >= 1)
    ev = sum(r["event_flag"] for r in p)
    comp = 100.0 * (1.0 - ev / len(p))
    results.append(
        {
            "id": "s2_taps",
            "desc": "1.2 N 짧은 탭(150 ms) 5회 @1 kHz",
            "criteria": "탭 5회 모두 눌림+뗌 검출, 압축률 ≥ 95 %",
            "measured": f"눌림 {press_hits}/5, 뗌 {release_hits}/5, 압축률 {comp:.2f} %",
            "pass": press_hits == 5 and release_hits == 5 and comp >= 95.0,
        }
    )

    # ---- s3: 8 s sustained press ----
    fs = 1000.0
    hold_s, hold_e = 2.0, 10.0

    def hold_force(t: float) -> float:
        if hold_s <= t < hold_e:
            edge = 0.05
            if t < hold_s + edge:
                return 1.5 * (t - hold_s) / edge
            if t > hold_e - edge:
                return 1.5 * (hold_e - t) / edge
            return 1.5
        return 0.0

    rows = make_rows(12000, fs, hold_force, seed=13)
    write_csv(rows, SCENARIO_DIR / "s3_long_press.csv")
    p = run_eventsense(rows)
    onset = events_in(p, hold_s, hold_s + 0.3, fs)
    release = events_in(p, hold_e - 0.1, hold_e + 0.3, fs)
    mid = p[int(3.0 * fs) : int(9.5 * fs)]
    ideal_amp = force_to_code(0.40 + 1.5) - force_to_code(0.40)
    mean_corr = sum(r["corrected"] for r in mid) / len(mid)
    retention = 100.0 * mean_corr / ideal_amp
    results.append(
        {
            "id": "s3_long_press",
            "desc": "1.5 N 지속 눌림 8 s @1 kHz (freeze 검증)",
            "criteria": "눌림/뗌 검출, 눌림 구간 보정값 유지율 ≥ 90 % (기준선 흡수 없음)",
            "measured": f"눌림 {onset}건, 뗌 {release}건, 유지율 {retention:.1f} %",
            "pass": onset >= 1 and release >= 1 and retention >= 90.0,
        }
    )

    # ---- s4: slow ramp (documented limitation) ----
    fs = 1000.0

    def ramp_force(t: float) -> float:
        if t < 5.0:
            return 0.0
        return min((t - 5.0) / 30.0, 1.0) * 2.0

    rows = make_rows(40000, fs, ramp_force, seed=14)
    write_csv(rows, SCENARIO_DIR / "s4_slow_ramp.csv")
    p = run_eventsense(rows)
    ev = sum(r["event_flag"] for r in p)
    max_corr = max(r["corrected"] for r in p)
    ramp_code = force_to_code(2.4) - force_to_code(0.4)
    slope = ramp_code / 30.0 / fs  # LSB per sample
    boundary = FREEZE_TH / EMA_TAU_SAMPLES  # LSB/sample above which freeze engages
    results.append(
        {
            "id": "s4_slow_ramp",
            "desc": f"0→2 N 30 s 램프 (기울기 {slope:.3f} LSB/샘플, 한계 {boundary:.3f})",
            "criteria": "설계 한계 문서화: 기울기 < 60/32 LSB/샘플이면 기준선에 흡수(미검출)가 예상 동작",
            "measured": f"이벤트 {ev}건, 최대 보정값 {max_corr} LSB (흡수 확인)",
            "pass": ev == 0 and max_corr < EVENT_TH,
        }
    )

    # ---- s5: spike/noise robustness ----
    fs = 1000.0
    rows = make_rows(4000, fs, lambda t: 0.0, seed=15, spike_prob=0.05, elec_noise_scale=2.0)
    write_csv(rows, SCENARIO_DIR / "s5_spike_noise.csv")
    p = run_eventsense(rows)
    ev = sum(r["event_flag"] for r in p)
    rate = 100.0 * ev / len(p)
    results.append(
        {
            "id": "s5_spike_noise",
            "desc": "스파이크 ±95 LSB 5 %(공칭의 4배) + 전기노이즈 2배, 무압력 4 s",
            "criteria": "오검출률 < 0.1 % (같은 부호 스파이크가 MA 윈도우에 겹치는 드문 경우만 허용)",
            "measured": f"이벤트 {ev}건 ({rate:.2f} %)",
            "pass": rate < 0.1,
        }
    )

    return results


def write_report(results: list[dict]) -> None:
    lines = [
        "# 시나리오 검증 결과",
        "",
        "`sim/run_scenarios.py`가 자동 생성. FSR-402 물리 모델(`sim/fsr_model.py`) 기반",
        "시나리오별 데이터에 골든 알고리즘을 돌리고 합격 기준을 판정한다.",
        "",
        "| ID | 시나리오 | 합격 기준 | 측정 결과 | 판정 |",
        "| --- | --- | --- | --- | :---: |",
    ]
    for r in results:
        verdict = "PASS" if r["pass"] else "FAIL"
        lines.append(
            f"| {r['id']} | {r['desc']} | {r['criteria']} | {r['measured']} | **{verdict}** |"
        )
    lines += [
        "",
        "## s4가 말하는 설계 한계 (보고서용)",
        "",
        "EMA 기준선(시정수 32샘플)은 기울기 `60/32 ≈ 1.9 LSB/샘플`(1 kHz에서 약",
        "1,875 LSB/s) 미만의 느린 압력 변화를 드리프트로 간주해 흡수한다. 이는 드리프트",
        "추적과 저속 신호 보존 사이의 본질적 트레이드오프이며, 파라미터(`BASELINE_SHIFT`,",
        "`FREEZE_THRESHOLD`)로 경계를 응용별 조정할 수 있다.",
        "",
        "## 임계값 유도 규칙",
        "",
        "무압력(프리로드 0.4 N) 동작점의 노이즈는 σ ≈ 10.05 LSB (전도도 노이즈 2 % +",
        "전기 노이즈 2 LSB). freeze 임계값 60 = 6σ, 이벤트 임계값 90 = 9σ.",
        "",
        "## 정수 EMA 바이어스 (알려진 특성)",
        "",
        "`baseline += diff >> 5`의 산술 시프트는 음수를 floor, 양수를 절사하므로",
        "기준선이 참값보다 약 16 LSB 아래(시프트 폭의 절반)에 평형을 이룬다. 보정값에",
        "+16 LSB 상수 오프셋으로 나타나며, 이벤트 임계값(90) 대비 충분히 작고 일정해",
        "검출 동작에는 영향이 없다. s1의 기준선 MAE 기준(25 LSB)은 이를 반영한 값이다.",
    ]
    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    results = run_all()
    write_report(results)
    all_pass = all(r["pass"] for r in results)
    for r in results:
        print(f"[{'PASS' if r['pass'] else 'FAIL'}] {r['id']}: {r['measured']}")
    print(f"Report written to {REPORT_PATH}")
    if not all_pass:
        sys.exit(1)


if __name__ == "__main__":
    main()
