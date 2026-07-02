# MATLAB to Basys 3 Workflow

이 문서는 EventSense-IP를 다음 순서로 완성하기 위한 작업 절차를 정리한다.

```text
MATLAB -> Simulink -> HDL Coder -> Verilog -> Vivado Simulation -> Basys 3 .bit
```

## 전체 그림

EventSense-IP는 센서 회로가 아니라 FPGA 안에서 동작하는 디지털 신호처리 IP이다.

```text
raw sensor sample
      |
      v
Moving Average Filter
      |
      v
EMA Baseline Tracker
      |
      v
Event Detector
      |
      v
corrected value + event flag
```

## 각 프로그램의 역할

| 단계 | 도구 | 역할 | 산출물 |
| --- | --- | --- | --- |
| 1 | MATLAB | 알고리즘 기준 답안 작성 | 그래프, 성능지표, golden output |
| 2 | Simulink | 하드웨어처럼 블록으로 모델링 | `.slx` 모델 |
| 3 | HDL Coder | Simulink 모델을 Verilog로 변환 | generated `.v` files |
| 4 | Vivado Simulation | Verilog가 맞게 동작하는지 검증 | waveform, simulation log |
| 5 | Vivado Synthesis/Implementation | FPGA에 들어갈 회로로 변환 | utilization/timing report |
| 6 | Generate Bitstream | Basys 3에 올릴 파일 생성 | `.bit` file |
| 7 | Hardware Demo | 실제 보드에서 확인 | LED/UART demo video |

## 1단계: MATLAB

목표는 알고리즘이 맞는지 먼저 확인하는 것이다.

해야 할 일:

1. `synthetic_sensor_data.csv` 읽기
2. moving average 계산
3. EMA baseline 계산
4. corrected value 계산
5. event flag 계산
6. RMSE, noise variance, compression ratio 계산

MATLAB에서는 아직 FPGA 생각을 너무 많이 하지 않는다. 대신 “이 알고리즘이 센서값을 개선한다”는 증거를 만든다.

보고서에 들어갈 그림:

- raw sensor signal
- true pressure
- corrected pressure
- event pulse
- performance table

## 2단계: Simulink

MATLAB에서 검증한 알고리즘을 Simulink 블록으로 옮긴다.

권장 블록 구조:

```text
From Workspace / Signal Builder
        |
        v
Moving Average Subsystem
        |
        v
Baseline Tracker Subsystem
        |
        v
Event Detector Subsystem
        |
        v
Scope / To Workspace
```

주의할 점:

- 모든 신호는 fixed-point로 만든다.
- sample input은 12-bit unsigned로 시작한다.
- baseline/corrected는 signed 16-bit 정도로 둔다.
- 나눗셈은 되도록 shift로 바꾼다.
- baseline update는 event 또는 큰 압력 변화 중에는 freeze한다.

## 3단계: HDL Coder

Simulink 모델이 MATLAB 결과와 맞으면 HDL Coder로 Verilog를 생성한다.

해야 할 일:

1. Simulink에서 EventSense subsystem을 선택
2. HDL Coder 또는 HDL Workflow Advisor 실행
3. Target language를 Verilog로 설정
4. FPGA vendor를 AMD/Xilinx로 설정
5. clock/reset/valid 신호를 명확히 설정
6. HDL code generation 실행

산출물:

```text
hdlsrc/
 ├─ eventsense_top.v
 ├─ moving_average.v
 ├─ baseline_tracker.v
 └─ event_detector.v
```

중요:

Basys 3가 HDL Workflow Advisor의 기본 보드 목록에 없을 수도 있다. 이 경우 HDL Coder로 Verilog만 생성하고, Vivado에서 직접 Basys 3 프로젝트를 만들어 bitstream을 생성한다.

## 4단계: Verilog 검증

HDL Coder가 만든 Verilog 또는 현재 `rtl/` 폴더의 수동 Verilog를 테스트벤치로 검증한다.

검증 기준:

- 같은 입력 CSV를 넣었을 때 MATLAB 결과와 Verilog 결과가 비슷해야 한다.
- event 개수와 event 위치가 크게 어긋나지 않아야 한다.
- corrected output이 true pressure를 따라가야 한다.

현재 repo에는 수동 RTL 초안이 있다.

```text
rtl/moving_average.v
rtl/baseline_tracker.v
rtl/event_detector.v
rtl/eventsense_top.v
tb/tb_eventsense_top.v
```

HDL Coder 결과가 나오면 둘 중 하나를 선택한다.

- HDL Coder 결과가 깔끔하면 HDL Coder Verilog를 최종 사용
- HDL Coder가 복잡하게 나오면 현재 수동 RTL을 최종 사용하고, MATLAB/Simulink는 검증 근거로 사용

## 5단계: Vivado 시뮬레이션

Vivado에서 새 프로젝트를 만들고 Verilog 파일과 testbench를 추가한다.

시뮬레이션 목표:

- 문법 오류 없음
- reset 후 정상 출력
- sensor sample 입력에 따라 corrected/event 출력 발생
- waveform 캡처

보고서에 넣을 것:

- waveform screenshot
- testbench 구조 설명
- MATLAB 결과와 Verilog 결과 비교표

## 6단계: Vivado 합성/구현

Basys 3의 FPGA part는 다음으로 설정한다.

```text
xc7a35tcpg236-1
```

이미 repo에 batch synthesis 스크립트가 있다.

```powershell
vivado -mode batch -source vivado/run_synth.tcl
```

산출물:

```text
vivado/synthesis_reports/utilization.rpt
vivado/synthesis_reports/timing_summary.rpt
vivado/synthesis_reports/power.rpt
```

보고서에 넣을 것:

- LUT 사용량
- FF 사용량
- DSP 사용량
- BRAM 사용량
- timing slack
- 최대 동작 주파수 추정

## 7단계: Basys 3용 .bit 생성

단순 데모부터 한다.

입력:

- 처음에는 스위치 또는 test pattern
- 이후 FSR + XADC

출력:

- LED: event flag 표시
- UART: raw, baseline, corrected, event 출력

Basys 3 실물 데모의 첫 목표:

```text
FSR 누름 -> event_flag = 1 -> LED 켜짐
```

그 다음 목표:

```text
PC serial monitor:
raw=1320, baseline=1012, corrected=308, event=1
```

## XADC 주의

FSR을 Basys 3 XADC에 연결할 때 입력 전압은 0~1V 범위를 넘기지 않는다.

절대 하지 말 것:

```text
FSR 전압분배 출력을 3.3V 범위 그대로 XADC에 연결
```

권장:

```text
FSR + resistor divider -> 0~1V 확인 -> JXADC 입력
```

보드에 연결하기 전에 멀티미터로 최대 전압을 확인한다.

## 초보 팀용 권장 순서

1. MATLAB 알고리즘 결과 만들기
2. Simulink fixed-point 모델 만들기
3. HDL Coder로 Verilog 생성 시도
4. 생성 Verilog가 어렵거나 이상하면 현재 수동 RTL 사용
5. Vivado에서 RTL simulation
6. Vivado synthesis report 확보
7. Basys 3 LED 데모
8. FSR + XADC + UART 데모

## 대회 보고서에서 쓸 표현

본 작품은 MATLAB/Simulink에서 알고리즘 동작을 검증한 뒤, fixed-point 구조로 변환하여 HDL Coder 및 Verilog RTL 수준에서 구현하였다. 이후 Vivado 시뮬레이션과 합성 리포트를 통해 FPGA 구현 가능성을 확인하고, Basys 3 보드에서 이벤트 출력 데모를 수행하였다.

