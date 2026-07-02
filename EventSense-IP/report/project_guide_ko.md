# EventSense-IP 프로젝트 가이드 (한글 설명서)

> 목적: 보드(Basys 3)가 도착하기 전까지, 내가 이 프로젝트를 **남에게 설명할 수 있는 상태**로 만든다.
> 이 문서 하나만 읽으면 프로젝트가 뭔지, 어떤 순서로 만들어졌는지, 발표 때 뭐라고 말할지 알 수 있다.

작성 기준일: 2026-06-30
대상 대회: 제27회 대한민국 반도체설계대전

---

## 1. 이 프로젝트가 뭔지

**EventSense-IP**는 저가형 압력/촉각 센서(FSR 같은 것)의 **흔들리는 값을 FPGA 안에서 실시간으로 보정**하고, 의미 있는 "눌림 이벤트"만 골라서 출력하는 **경량 디지털 신호처리 IP**다.

### 풀려는 문제

저가형 압력 센서는 두 가지 골치 아픈 특성이 있다.

1. **잡음(noise)**: 누르지 않아도 값이 계속 흔들린다.
2. **기준선 드리프트(baseline drift)**: 시간이 지나면 "안 누른 상태"의 기준값이 천천히 밀린다.

이 값을 그대로 쓰면 오검출, 장시간 측정 오류, 불필요한 데이터 전송이 생긴다.

### 해결 방식

세 단계 블록으로 신호를 다듬는다.

1. **이동평균(Moving Average)** 으로 순간 잡음을 줄인다.
2. **EMA 기준선 추적(Baseline Tracker)** 으로 천천히 변하는 기준선을 따라가되, 진짜 눌림이 감지되면 기준선 업데이트를 멈춘다(freeze).
3. **이벤트 검출(Event Detector)** 로 임계값을 넘는 변화만 이벤트로 출력한다.

결과적으로 **보정된 값(corrected value)** 과 **이벤트 플래그(event flag)** 두 개를 내보낸다.

### 왜 이 주제가 대회에 맞나

- 대회 조건의 "FPGA 검증 설계 작품" / "HDL로 구현한 반도체용 알고리즘 작품" 방향에 맞다.
- ADC나 아날로그 센서 회로를 직접 설계하지 않는다 → 회로 경험이 적은 팀도 완주 가능.
- Python/MATLAB 시뮬레이션 → Verilog RTL → Vivado 합성 리포트 → Basys 3 데모까지, **완성도를 단계별로 증명**할 수 있다.

---

## 2. 전체 신호 흐름

```text
raw sensor sample (12-bit)
        │
        ▼
 ┌──────────────────────┐
 │ Moving Average Filter │  최근 4개 샘플 평균 (÷4 대신 >>2)
 └──────────────────────┘  → 순간 잡음 제거
        │  smooth
        ▼
 ┌──────────────────────┐
 │ EMA Baseline Tracker  │  기준선을 천천히 추적 (>>5)
 │   - freeze 로직       │  눌림 감지 시 기준선 갱신 정지
 └──────────────────────┘  → baseline, corrected = smooth - baseline
        │  corrected
        ▼
 ┌──────────────────────┐
 │   Event Detector      │  |corrected 변화| ≥ 임계값일 때만
 └──────────────────────┘  → event_flag, event_value
        │
        ▼
corrected value + event flag
```

핵심 파라미터(소프트웨어/RTL 공통):

| 파라미터 | 값 | 의미 |
| --- | ---: | --- |
| window | 4 | 이동평균 샘플 수 |
| baseline_shift | 5 | 기준선 추적 속도(>>5, 느리게) |
| freeze_threshold | 60 | 이 이상 차이나면 눌림으로 보고 기준선 freeze |
| event_threshold | 90 | 이 이상 변화해야 이벤트로 인정 |

---

## 3. 각 폴더 역할

EventSense-IP 폴더 안의 구조다. (보드 없이도 의미 있는 폴더 위주)

| 폴더 | 역할 | 한 줄 설명 |
| --- | --- | --- |
| `data/` | 데이터 | 합성 센서 데이터(CSV), 처리 결과, RTL 검증용 기대벡터 |
| `sim/` | Python 모델 | 알고리즘 "정답"을 만드는 곳 (golden model) |
| `matlab/` | MATLAB 모델 | 알고리즘을 MATLAB으로도 검증 |
| `simulink/` | Simulink 모델 | 알고리즘을 하드웨어처럼 블록으로 모델링 |
| `hdl_codegen/` | HDL Coder 결과 | Simulink → Verilog 자동변환 결과물 (가능성 증명용) |
| `rtl/` | **수동 RTL** | **최종 FPGA에 들어가는 직접 작성한 Verilog** |
| `tb/` | 테스트벤치 | RTL이 Python 정답과 일치하는지 검증 |
| `fpga/basys3/` | 보드 연결 | Basys 3 핀 배치(XDC) + 보드용 top 모듈 |
| `vivado/` | 빌드 | 합성 스크립트, 합성 리포트, 실제 빌드 결과(bitstream) |
| `report/` | (이 폴더) | 모든 문서 — 안내는 `report/README.md` 참고 |

> 기억할 점: **`rtl/` 가 진짜 최종 소스**다. `hdl_codegen/`은 "Simulink로도 만들 수 있다"는 걸 보여주는 보조 증거다. (자세한 내용은 `rtl_source_strategy.md` 참고)

---

## 4. 핵심 파일 설명

### 신호처리 핵심 (RTL — 최종 소스)

| 파일 | 설명 |
| --- | --- |
| `rtl/moving_average.v` | 최근 4샘플 이동평균. `>>2`로 나눗셈 대체 |
| `rtl/baseline_tracker.v` | EMA 기준선 추적 + freeze 로직. `corrected = smooth - baseline` |
| `rtl/event_detector.v` | 보정값 변화가 임계값 이상일 때만 이벤트 출력 |
| `rtl/eventsense_top.v` | 위 3개를 연결하는 최상위. 출력들을 `out_valid` 기준으로 정렬 |

### 보드 연결

| 파일 | 설명 |
| --- | --- |
| `fpga/basys3/eventsense_basys3_top.v` | 스위치/LED/7세그먼트에 IP를 연결한 데모 wrapper |
| `fpga/basys3/basys3_eventsense.xdc` | Basys 3 물리 핀 배치 + 100MHz 클럭 제약 |

### 알고리즘 정답(golden model)

| 파일 | 설명 |
| --- | --- |
| `sim/generate_sensor_data.py` | 합성 센서 데이터 생성 (잡음+드리프트+눌림 포함) |
| `sim/eventsense_algorithm.py` | Python 기준 알고리즘 + 성능지표 계산 |
| `sim/export_rtl_expected.py` | RTL 검증용 기대벡터 내보내기 |
| `sim/plot_results.py` | 결과 그래프 생성 |

### 검증

| 파일 | 설명 |
| --- | --- |
| `tb/tb_eventsense_selfcheck.v` | 2000샘플을 RTL에 넣고 Python 정답과 한 샘플씩 비교 |
| `vivado/run_synth.tcl` | Vivado 배치 합성 스크립트 |
| `vivado/run_selfcheck_xsim.bat` | xsim 셀프체크 실행 배치 |

### 보드 데모 입출력 (외워두면 발표에 좋음)

| 신호 | 핀/스위치 | 의미 |
| --- | --- | --- |
| `clk` | 100MHz (W5) | 시스템 클럭 |
| `btnC` | 가운데 버튼 (U18) | 리셋 |
| `sw[11:0]` | 스위치 12개 | 센서 샘플 입력값 |
| `sw[15:14]` | 스위치 2개 | 표시 모드 선택 (00 smooth / 01 baseline / 10 corrected / 11 event) |
| `led[11:0]` | LED | 선택된 값 표시 |
| `led[12]` | LED | out_valid |
| `led[13]` | LED | baseline freeze 상태 |
| `led[14]` | LED | 이벤트 발생(잠깐 유지) |
| `led[15]` | LED | 부호 비트 |
| `seg`, `an` | 7세그먼트 | 선택된 값 16진수 표시 |

---

## 5. Python → RTL → Vivado 흐름

이 프로젝트는 "알고리즘이 맞다"를 먼저 증명하고, 점점 하드웨어로 내려가는 구조다.

```text
1) Python 모델      알고리즘 정답을 만든다 (golden model)
        │            sim/eventsense_algorithm.py
        ▼
2) MATLAB / Simulink  같은 알고리즘을 하드웨어 블록으로 모델링
        │            fixed-point 구조로 정리
        ▼
3) HDL Coder        Simulink → Verilog 자동변환 (가능성 증명)
        │            hdl_codegen/
        ▼
4) 수동 RTL         직접 작성한 Verilog를 최종 소스로 확정
        │            rtl/*.v
        ▼
5) 셀프체크 시뮬     RTL 출력 == Python 정답인지 한 샘플씩 비교
        │            tb/tb_eventsense_selfcheck.v  →  PASS (2000샘플)
        ▼
6) Vivado 합성/구현  FPGA 회로로 변환, 자원/타이밍 리포트 확보
        │            vivado/run_synth.tcl
        ▼
7) Bitstream 생성   Basys 3에 올릴 .bit 파일 생성  →  완료
        │            eventsense_basys3_top.bit
        ▼
8) 보드 데모        (보드 도착 후) 스위치/LED로 동작 시연
```

**현재 위치: 7번까지 완료.** Bitstream까지 만들어져 있고, 8번(실물 데모)만 보드 도착을 기다리는 중이다.

검증의 핵심 한 줄:
> "RTL 출력이 Python 정답 모델과 2000샘플 전부 일치(PASS)했고, Vivado에서 합성·구현·bitstream 생성까지 마쳤다."

---

## 6. 발표 때 어떻게 말할지

### 30초 엘리베이터 피치

> "저가형 압력 센서는 누르지 않아도 값이 흔들리고 기준선이 밀립니다. 저희는 이 잡음과 드리프트를 FPGA 안에서 실시간으로 보정하고, 의미 있는 눌림만 이벤트로 뽑아내는 경량 신호처리 IP, **EventSense-IP**를 만들었습니다. Python으로 알고리즘을 검증하고, Verilog로 구현해 Vivado 합성·bitstream까지 완료했으며, Artix-7 기준 LUT 약 250개, 타이밍 여유 +2.3ns로 100MHz에서 안정 동작합니다."

### 3단계 스토리라인

1. **문제**: 저가 센서는 잡음 + 기준선 드리프트 때문에 그대로 못 쓴다.
2. **해결**: 이동평균 → 기준선 추적(freeze 포함) → 이벤트 검출, 3단 파이프라인으로 보정.
3. **증명**: Python 정답 모델 ↔ RTL 셀프체크 2000샘플 PASS → Vivado 합성/타이밍 통과 → bitstream 생성 완료.

### 예상 질문 & 답변

- **Q. 왜 나눗셈을 안 쓰고 시프트(>>)를 쓰나요?**
  A. FPGA에서 나눗셈은 자원을 많이 먹습니다. 평균을 4로, 기준선을 32로 나누는 자리에 `>>2`, `>>5`를 써서 자원과 지연을 줄였습니다.

- **Q. 눌렀을 때 기준선이 같이 따라 올라가지 않나요?**
  A. 차이가 freeze_threshold(60)를 넘으면 "진짜 눌림"으로 보고 기준선 업데이트를 멈춥니다(freeze). 그래서 실제 압력이 기준선에 흡수되지 않습니다.

- **Q. HDL Coder로 만든 건가요, 직접 짠 건가요?**
  A. 둘 다 했습니다. Simulink→HDL Coder로 자동변환이 가능함을 보였고, **최종 bitstream은 검증된 수동 RTL**을 사용했습니다. (자세히는 `rtl_source_strategy.md`)

- **Q. 실제 센서로도 되나요?**
  A. 현재는 스위치 입력 데모이고, 실제 센서는 FSR 센서 + 전압분배 회로 + Pmod AD1 ADC로 확장 예정입니다. XADC는 대안으로 고려할 수 있지만, 현재 구매/확장 방향은 Pmod AD1입니다.

- **Q. 성능 수치는?**
  A. (Python 모델, 2000샘플 기준) 잡음 분산 약 77% 감소, RMSE 약 21% 감소, 이벤트 압축률 약 97%입니다. 하드웨어는 LUT 약 250 / FF 201, 타이밍 여유 +2.3ns입니다.

---

## 7. 한눈에 보는 현재 상태

| 항목 | 상태 |
| --- | --- |
| Python 알고리즘 검증 | ✅ 완료 |
| MATLAB / Simulink 모델 | ✅ 완료 |
| HDL Coder 자동변환 | ✅ 0 errors / 0 warnings |
| 수동 RTL 작성 | ✅ 완료 (최종 소스) |
| RTL 셀프체크 시뮬 | ✅ PASS (2000샘플) |
| Vivado 합성/구현 | ✅ 타이밍 통과 |
| Bitstream 생성 | ✅ 완료 |
| Basys 3 실물 데모 | ⏳ 보드 도착 대기 |
| FSR 실센서 확장 | ⏳ 부품 추가 구매 후 |

---

### 함께 보면 좋은 문서

- `hardware_summary.md` — 심사관용 하드웨어 성능 요약표
- `rtl_source_strategy.md` — HDL Coder vs 수동 RTL 관계 (방어용)
- `bringup_checklist.md` — 보드 도착 후 해야 할 일 + 추가 구매 목록
