# EventSense-IP

저가형 FSR 압력센서의 흔들리는 값을 FPGA에서 실시간으로 보정하고, 의미 있는 변화만 이벤트로 전송하는 경량 신호처리 IP다.

    FSR → Pmod AD1 → Moving Average → EMA Baseline → Event Detector → UART

## 검증 상태

| 항목 | 결과 |
| --- | --- |
| Python·MATLAB 알고리즘 | 동일 지표 교차검증 |
| Simulink·HDL Coder | Verilog 생성 완료, 0 error / 0 warning |
| 수동 RTL self-check | 2,000샘플 × 5신호 100% 일치 |
| Vivado 구현 | LUT 1.25%, FF 0.53%, DSP/BRAM 0, WNS +2.235 ns |
| 실제 보드 | Basys 3 + Pmod AD1 + FSR + UART 동작 |
| 실제 통신량 | 60초 시험에서 97.165% 절감 |
| 정량 힘 검증 | 0.520~1.501 N에서 독립 검증 MAE 0.101 N |
| 센서 한계 측정 | 50 g 반복 CV 4.531%, 1분/10분 드리프트 2.702%/8.385% |

## 폴더 구조

| 폴더 | 내용 |
| --- | --- |
| [rtl](rtl/) | 최종 수동 Verilog RTL |
| [tb](tb/) | RTL·SPI·UART 테스트벤치 |
| [sim](sim/) | Python 골든 모델, 데이터 생성, UART 캡처 |
| [matlab](matlab/) | MATLAB 교차검증 |
| [simulink](simulink/) | Simulink 모델과 재생성 스크립트 |
| [hdl_codegen](hdl_codegen/) | HDL Coder 실행 스크립트와 핵심 생성 Verilog |
| [fpga/basys3](fpga/basys3/) | Basys 3 top과 XDC |
| [vivado](vivado/) | self-check·합성·비트스트림 빌드 스크립트 |
| [bitstreams](bitstreams/) | 데모·실센서·정량 측정용 bitstream |
| [captures](captures/) | 정량 힘 검증의 원시 UART BIN·CSV |
| [data](data/) | 재현에 필요한 입력·골든 벡터 |
| [report](report/) | 최종 문서와 검증 근거 |

## 가장 많이 쓰는 명령

프로젝트 폴더에서:

    python sim/generate_sensor_data.py
    python sim/eventsense_algorithm.py
    python sim/plot_results.py
    cmd /c vivado\run_selfcheck_xsim.bat

Vivado 재빌드 방법은 [vivado/README.md](vivado/README.md), 보드 연결과 사용법은 [report/보드_브링업_체크리스트.md](report/보드_브링업_체크리스트.md)를 따른다.
