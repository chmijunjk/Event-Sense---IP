# Vivado Flow

## 목표

보드가 없어도 먼저 RTL 합성 결과를 확보한다.

## 실행

Vivado 설치 후 `EventSense-IP` 폴더에서 실행:

```powershell
vivado -mode batch -source vivado/run_synth.tcl
```

생성되는 파일:

```text
vivado/synthesis_reports/utilization.rpt
vivado/synthesis_reports/timing_summary.rpt
vivado/synthesis_reports/power.rpt
vivado/synthesis_reports/eventsense_synth.dcp
```

## 보고서에 쓸 항목

- LUT
- FF
- DSP
- BRAM
- Worst Negative Slack
- Fmax 추정

## 다음 단계

Basys 3 보드가 도착하면 XADC 입력, LED 출력, UART 출력용 wrapper와 XDC 제약 파일을 추가한다.

