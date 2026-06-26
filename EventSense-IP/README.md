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
   - 보정값이 임계값보다 클 때만 이벤트를 출력합니다.
   - 전체 샘플 중 이벤트 샘플만 전송하므로 데이터량을 줄일 수 있습니다.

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

Codex bundled Python을 쓸 때는 루트 폴더에서 다음처럼 실행할 수 있습니다.

```powershell
& "C:\Users\kjs85\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe" EventSense-IP\sim\generate_sensor_data.py
& "C:\Users\kjs85\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe" EventSense-IP\sim\eventsense_algorithm.py
& "C:\Users\kjs85\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe" EventSense-IP\sim\plot_results.py
```

## Hardware Note

Basys 3의 XADC에 FSR 전압을 넣을 때는 입력 범위를 0~1V 안으로 제한해야 합니다. 3.3V를 그대로 XADC 입력에 넣으면 보드 손상 위험이 있습니다.

