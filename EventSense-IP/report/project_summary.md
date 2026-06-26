# EventSense-IP Project Summary

## 한 줄 설명

저가형 FSR/촉각 센서의 잡음과 baseline drift를 FPGA에서 실시간 보정하고, 의미 있는 압력 변화만 이벤트로 출력하는 경량 반도체 신호처리 IP.

## 문제

저가형 압력 센서는 실제로 누르지 않아도 값이 흔들리고, 시간이 지나면서 기준선이 천천히 밀릴 수 있다. 이 상태로 센서값을 그대로 쓰면 오검출, 장시간 측정 오류, 불필요한 데이터 전송이 발생한다.

## 해결 방법

EventSense-IP는 다음 3개 블록으로 구성된다.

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

## 검증 계획

1. 합성 센서 데이터 생성
2. Python/MATLAB 알고리즘 검증
3. Verilog RTL 구현
4. Testbench 시뮬레이션
5. Vivado 합성 리포트 확보
6. Basys 3에서 LED/UART 데모

## 구매 목록

| 항목 | 용도 |
| --- | --- |
| Basys 3 | FPGA 검증 |
| USB-A to Micro-B 케이블 | 전원/프로그래밍 |
| FSR402 호환 압력센서 2~3개 | 실제 센서 데모 |
| 저항 키트 | FSR 전압분배 |
| 브레드보드 | 납땜 없는 실험 |
| 점퍼선 | 배선 |
| 스펀지/테이프/집게 | 반복 누름 실험 고정 |

## 주의

FSR 센서 출력은 XADC 입력으로 넣기 전에 반드시 0~1V 범위로 제한한다.

