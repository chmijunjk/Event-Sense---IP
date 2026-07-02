# EventSense-IP

저가형 촉각/압력 센서의 흔들리는 값을 FPGA에서 실시간으로 보정하고, 의미 있는 눌림 이벤트만 출력하는 경량 신호처리 IP입니다.

## Project Goal

회로설계 경험이 많지 않은 팀도 완주할 수 있도록 범위를 디지털 신호처리 IP로 제한합니다.

```text
Synthetic Sensor Data 또는 FSR Sensor
        -> Moving Average Filter
        -> EMA Baseline Tracker
        -> Event Detector / Compressor
        -> corrected_value, event_flag
```

## Why This Works

- 대회 조건의 `FPGA 검증 설계 작품` 또는 `HDL로 구현한 반도체용 알고리즘 작품` 방향에 맞습니다.
- ADC나 아날로그 센서 회로를 직접 설계하지 않습니다.
- Python/MATLAB 시뮬레이션, Verilog RTL, Vivado 합성 리포트, Basys 3 데모로 완성도를 보여줄 수 있습니다.

## Algorithm

1. `moving_average`
   - 최근 4개 센서 샘플 평균으로 순간 잡음을 줄입니다.
   - FPGA에서는 `/4` 대신 `>> 2`를 사용합니다.

2. `baseline_tracker`
   - 천천히 변하는 기준선 drift를 EMA 방식으로 추적합니다.
   - 눌림 이벤트가 감지될 때는 baseline 업데이트를 멈춰, 실제 압력값이 기준선으로 흡수되지 않게 합니다.

3. `event_detector`
   - 직전에 전송한 값과의 변화량이 임계값 이상일 때만 이벤트를 출력하는 델타 방식입니다.
   - 누르는 순간과 떼는 순간이 모두 이벤트로 잡히고, 전체 샘플 중 이벤트 샘플만 전송하므로 데이터량을 줄일 수 있습니다.

## Performance Metrics

- RMSE reduction
- Drift error reduction
- Noise variance reduction
- Event compression ratio
- LUT/FF usage
- Latency
- Fmax

## First Commands

```powershell
cd EventSense-IP
python sim/generate_sensor_data.py
python sim/eventsense_algorithm.py
python sim/plot_results.py
```

RTL self-check (Vivado 필요):

```powershell
cmd /c vivado\run_selfcheck_xsim.bat
```

## Documents

진행 현황, 발표 자료, 브링업 체크리스트 등 모든 문서는 [report/README.md](report/README.md)에서 안내합니다.

## Hardware Note

실센서 입력은 XADC 대신 **Pmod AD1 (12-bit SPI ADC)** 을 사용하기로 확정했습니다.
FSR 전압분배 출력이 Pmod AD1 입력 범위(0~3.3V) 안인지 배선 전에 멀티미터로 확인합니다.
(XADC는 0~1V 제한 때문에 실수 시 보드 손상 위험이 있어 제외)

