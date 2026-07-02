# 하드웨어 성능 요약 (Hardware Summary)

> 심사관용 한 장 요약. 모든 수치는 실제 Vivado 빌드 리포트에서 가져온 값이다.
> 출처 리포트는 문서 맨 아래 "근거 파일"에 적어 두었다.

작성 기준일: 2026-07-02 (1 kHz 샘플 enable + 리셋 동기화 반영 빌드 기준)

---

## 핵심 요약표

| 항목 | 결과 | 비고 |
| --- | --- | --- |
| **Target FPGA** | xc7a35tcpg236-1 (Artix-7) | Basys 3 탑재 칩 |
| **Board** | Digilent Basys 3 | |
| **Tool** | Vivado 2026.1 | |
| **Clock** | 100 MHz (period 10.0 ns) | `sys_clk_pin`, 핀 W5 |
| **LUT 사용량** | 259 / 20,800 (**1.25%**) | 구현(placed) 기준. 합성 시 263 |
| **FF 사용량** | 221 / 41,600 (**0.53%**) | Slice Registers (모두 FDRE) |
| **Slice 사용량** | 95 / 8,150 (1.17%) | |
| **DSP** | 0 / 90 | 곱셈기 미사용 (시프트로 대체) |
| **BRAM** | 0 / 50 | 블록램 미사용 |
| **WNS (Setup slack)** | **+2.235 ns** | 양수 → 타이밍 통과 |
| **WHS (Hold slack)** | +0.175 ns | 양수 → 홀드 통과 |
| **TNS / 실패 endpoint** | 0.000 ns / 0개 | 위반 없음 |
| **Timing pass** | ✅ **All timing constraints met** | |
| **Bitstream generated** | ✅ **eventsense_basys3_top.bit** | "Bitgen Completed Successfully" |

---

## 타이밍 해석 (발표용)

- 클럭 주기 10.0 ns(=100 MHz) 제약에서 **WNS = +2.235 ns**.
- 즉 가장 빡빡한 경로도 약 7.77 ns만에 끝나 **2.2 ns의 여유**가 있다.
- 추정 최대 주파수(Fmax) ≈ 1 / (10.0 − 2.235) ns ≈ **약 129 MHz**.
  → 100 MHz 목표 대비 약 29% 여유. 안정적으로 동작한다.
- Hold slack(WHS)도 +0.175 ns로 양수 → 홀드 위반 없음.

> 한 줄 요약: **"100 MHz에서 setup 여유 +2.2 ns, hold 여유 +0.18 ns, 위반 0건으로 타이밍을 모두 만족했다."**

---

## 자원 사용 해석 (발표용)

- 전체 칩의 **LUT 1.2%, FF 0.5%** 만 사용 → 매우 가벼운 IP.
- **DSP·BRAM 0개**: 나눗셈을 시프트(`>>2`, `>>5`)로 대체했고, 큰 버퍼가 필요 없는 스트리밍 구조라 곱셈기·메모리가 필요 없다.
- 자원 여유가 크다 → 채널을 여러 개 복제하거나(멀티 센서), UART/SPI ADC(Pmod AD1) 같은 주변 로직을 붙일 공간이 충분하다.

> 한 줄 요약: **"Artix-7 자원의 1% 남짓만 쓰는 초경량 IP. DSP·BRAM 0개."**

---

## 검증(Functional) 결과 — 참고

하드웨어 자원/타이밍과 별개로, 기능 정확도는 시뮬레이션으로 검증했다.

| 항목 | 결과 |
| --- | --- |
| RTL 셀프체크 (Python golden 대비) | ✅ PASS, 2000샘플 전부 일치 |
| 잡음 분산 감소 (zero-pressure) | 713.3 → 163.6 (**약 77% 감소**) |
| RMSE 감소 | 30.72 → 24.37 (**약 21% 감소**) |
| 이벤트 압축률 | **약 97.15%** (2000샘플 중 57개만 이벤트) |

---

## 근거 파일 (출처)

모든 하드웨어 수치는 아래 실제 빌드 산출물에서 확인할 수 있다.

git에 들어가는 사본 (빌드 폴더를 지워도 남는 근거):

```text
vivado/synthesis_reports/eventsense_basys3_top_utilization_placed.rpt
vivado/synthesis_reports/eventsense_basys3_top_timing_summary_routed.rpt
vivado/synthesis_reports/eventsense_basys3_top_power_routed.rpt
```

원본 빌드 산출물 (git 미추적, 재빌드하면 갱신됨):

```text
자원 사용량:
  vivado/build_basys3/.../impl_1/eventsense_basys3_top_utilization_placed.rpt
  vivado/build_basys3/.../synth_1/eventsense_basys3_top_utilization_synth.rpt

타이밍:
  vivado/build_basys3/.../impl_1/eventsense_basys3_top_timing_summary_routed.rpt
    → Design Timing Summary: WNS 2.235 / WHS 0.175 / "All ... constraints are met"
    → Clock Summary: sys_clk_pin 10.000ns / 100.000 MHz

Bitstream:
  vivado/build_basys3/.../impl_1/eventsense_basys3_top.bit  (약 2.19 MB, 2026-07-02 빌드)

기능 검증:
  report/verification/verilog_selfcheck_summary.md  → PASS
  report/performance_metrics.md                     → 성능지표
```

> 주의: 위 수치는 현재 빌드 기준이다. RTL을 수정해 다시 합성하면 값이 조금 바뀔 수 있으니, 최종 발표 직전에 한 번 더 리포트를 확인할 것.
