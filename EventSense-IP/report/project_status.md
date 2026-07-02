# EventSense-IP 진행 현황 및 남은 계획

작성 기준일: 2026-07-02
대상 대회: 제27회 대한민국 반도체설계대전

## 한 줄 요약

알고리즘 검증 → RTL 구현 → RTL 자동 검증 → Vivado 구현(비트스트림)까지 완료.
남은 것은 **보드 데모(보드 도착 대기 중)** 와 **FSR + Pmod AD1 실센서 확장**.

## 완료된 것

| 단계 | 상태 | 근거 |
| --- | --- | --- |
| 합성 센서 데이터 생성 | 완료 | `data/synthetic_sensor_data.csv` (2000 샘플) |
| Python 알고리즘 검증 | 완료 | [performance_metrics.md](performance_metrics.md) |
| MATLAB 교차검증 | 완료 | Python과 지표 소수점까지 일치 |
| Simulink 모델 + HDL Coder 변환 | 완료 | 0 error / 0 warning, [verification/hdl_codegen_summary.md](verification/hdl_codegen_summary.md) |
| 수동 Verilog RTL 구현 | 완료 | `rtl/` 4개 모듈 |
| RTL 자동 self-check | **PASS** | 2000 샘플 전체를 Python 골든 모델과 비교, [verification/verilog_selfcheck_summary.md](verification/verilog_selfcheck_summary.md) |
| Vivado 합성/구현/비트스트림 | 완료 | LUT 253 (1.22%), FF 201 (0.48%), WNS +2.314 ns, [hardware_summary.md](hardware_summary.md) |
| Basys 3 데모 래퍼 | 완료 | 스위치 입력 + LED/7세그 출력 |

## 최근 수정 (2026-07-02)

Basys 3 래퍼의 두 가지 문제를 수정했다 (`fpga/basys3/eventsense_basys3_top.v`).

1. **샘플 속도**: 기존에는 `in_valid=1`로 100 MHz마다 샘플이 들어가 EMA 기준선이
   마이크로초 안에 수렴해 버렸다. 클럭 분주기(`SAMPLE_DIV=100_000`)를 추가해
   시뮬레이션과 같은 **1 kHz 샘플링**으로 맞췄다. 이제 기준선 추적이 사람 눈에 보인다.
2. **리셋 동기화**: 비동기 입력 `btnC`를 2단 FF로 동기화한 뒤 리셋으로 사용.

검증: xvlog/xelab 통과 + 전용 테스트벤치(xsim)로 `out_valid`가 정확히 분주 간격으로
나오는 것 확인. 수정 후 비트스트림 재생성 완료 (수치는 [hardware_summary.md](hardware_summary.md) 참고).

## 남은 작업 (우선순위 순)

### 1. 보드 도착 후: 스위치 데모 (보드만 있으면 바로 가능)

- [bringup_checklist.md](bringup_checklist.md) 따라 비트스트림 다운로드
- 스위치로 스텝 입력 → LED/7세그로 기준선 추적, freeze, 이벤트 확인
- **데모 영상 촬영** (발표 자료용)

### 2. FSR + Pmod AD1 실센서 확장

- FSR402 + 전압분배 → Pmod AD1 (12-bit SPI ADC) → JA 포트
- SPI master 모듈 작성 (Pmod AD1 프로토콜, ~수십 줄)
- SPI 읽기 완료 신호가 현재 래퍼의 `sample_tick` 자리를 그대로 대체
- XADC 방식은 쓰지 않기로 결정 (0~1 V 제한이 위험해서 Pmod AD1로 확정)

### 3. (여유 있으면) UART 이벤트 출력

- TX 전용 UART로 이벤트 샘플만 PC 전송
- "전체 대비 2.85%만 전송" (압축률 97.15%) 주장을 실물로 증명하는 수단
- 필수는 아님 — 보드 데모가 안정된 뒤에만

### 4. 발표 자료

- 헤드라인 지표는 **무압력 노이즈 분산 77% 감소**와 **데이터 97% 압축**으로.
  (RMSE 20.7% 감소는 보조 지표로)
- 검증 스토리 강조: Python ↔ MATLAB 교차검증, RTL self-check가 실제 버그
  (파이프라인 정렬, warm-up 초기화)를 잡아낸 이력
- RTL 출처 질문 대비: [rtl_source_strategy.md](rtl_source_strategy.md)

## 리스크 / 주의사항

- FSR 배선 시 전압분배 출력이 Pmod AD1 입력 범위(0~3.3 V) 안인지 먼저 멀티미터로 확인
- 보드 데모 전에 비트스트림이 **최신 래퍼로 빌드된 것**인지 확인
  (`vivado/build_basys3/.../impl_1/eventsense_basys3_top.bit` 날짜 확인)
- Vivado 빌드 산출물(`build_basys3/`)은 git에 안 들어간다. 근거 리포트는
  `vivado/synthesis_reports/`에 복사해 둔 것을 쓴다.
