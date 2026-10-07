# 검증 및 PPA 계획

기획상의 세 단계는 V0(고정 우선순위·flat 주소), V1(라운드로빈·flat 주소),
V2(라운드로빈·word-serial 프레임)다. 최종 RTL은 변경 효과를 분리하기 위해
아래 세 비교쌍으로 검증·합성했다.

| 계층 | 비교쌍 | 고정하는 것 | 확인하는 것 |
| --- | --- | --- | --- |
| 중재 | V0 대 V1-flat-F0 | flat 주소, 1-entry 출력 | fixed 대 round-robin |
| 큐 | V1-flat-F0 대 V1-flat-FIFO-D4 | flat 중재·주소 포맷 | FIFO 추가 비용 |
| 프로토콜 | V1-row-F0 대 V2-F0 | 공통 `aer_row_batcher`, 요청 패턴 | flat burst 대 frame |

**FIFO depth 1/3/4 실험은 V1-flat에만 붙였다. V1-row와 V2는 모두 FIFO depth
0이다.** 따라서 V1-flat-FIFO-D4와 V2를 직접 비교해 “프로토콜 효과”라고 부르지
않는다.

## 0. 최종 회귀 상태 (2026-08-24)

| 회귀 | 확인 범위 | 결과 |
| --- | --- | --- |
| V0/V1-flat | 256개 주소, fixed starvation, RR 공정성, stall, consume-and-replace | PASS |
| V1-flat FIFO | D1/D3/D4 용량, full/empty, 동시 pop/push, stall, reset recovery | PASS |
| frame codec | k=1/2/3/4/8/16, tag 문법, 오름차순 열, TX/RX backpressure | PASS |
| V1-row/V2 통합 | multi-hot ack, sparse mask, row RR wrap, 3단 stall, mid-transfer reset | PASS |
| RX malformed | 오류 9건 검출, 정상 이벤트 8건 복원, RX stall 4회 | PASS |

로컬 XSim과 대회 서버 Xcelium의 최종 회귀가 모두 통과했다. 이 상태는 directed
기능 회귀의 완료를 뜻하며, 아직 수행하지 않은 랜덤 부하 통계나 SAIF 전력을
포함한다는 뜻은 아니다.

## 1. 필수 시나리오

- [x] 단일 이벤트: 16×16의 모든 256개 주소를 한 번씩 순회
- [x] 동시 이벤트: fixed starvation과 flat RR 공정성, 여러 행의 row RR wrap
- [x] 행 burst와 sparse mask: high bit, `0x8421`, `0xA55A`
- [x] directed backpressure: V1 채널, V2 word 채널, RX 출력 각각 stall
- [x] FIFO: D1/D3/D4의 수용 용량 D+1, full/empty, 동시 pop/push
- [x] reset: idle, pending, 전송 중 reset과 clean recovery
- [x] 버스트 길이 k=1, 2, 3, 4, 8, 16의 워드·payload bit 측정
- [x] malformed frame 주입과 RX 폐기·재동기화
- [ ] 균일 랜덤 부하 5%, 25%, 50%, 75%, 포화의 처리량·지연 통계
- [ ] hotspot 장기 실행의 p95/p99 지연과 Jain 공정성 지수
- [ ] 소스가 멈추지 못하는 mode B와 overflow/drop 계수

마지막 세 항목은 후속 성능 실험이다. 특히 mode B가 RTL/TB에 없으므로 현재
회귀에서 손실률을 산출하지 않는다.

## 2. scoreboard 규칙

- flat V0/V1은 one-hot `req_ack`이 발생한 에지에 해당 주소를 expected queue에
  넣는다. ack은 downstream emission이 아니라 1-entry arbiter stage 수용을 뜻한다.
- V1-row/V2는 multi-hot `req_ack`의 모든 주소를 같은 accepted batch로 넣는다.
  ack은 live `req`의 부분집합이어야 하고 한 행에만 속해야 한다.
- flat 출력 또는 RX 출력의 `valid && ready`마다 expected 주소를 하나 꺼내
  비교한다. 중복, 유령, 누락과 오름차순 열 위반은 즉시 실패다.
- V2는 `aer_frame_rx`가 복원한 `{row, col}`을 원본 accepted batch와 비교한다.
- reset은 DUT의 pending stage/FIFO/batch/frame과 scoreboard의 pre-reset expected
  항목을 함께 flush한다. reset 뒤 pre-reset 이벤트가 나오면 ghost로 실패한다.
- 모든 인터페이스에서 `valid && !ready`인 동안 valid와 payload가 안정적인지
  별도 assertion으로 확인한다.

향후 mode B를 추가하면 `accepted`, `coalesced`, `dropped`, `emitted`,
`flushed_by_reset`을 별도로 세고 다음 보존식을 사용한다.

```
accepted = emitted + queued + dropped_after_accept + flushed_by_reset
```

## 3. 성능 지표

### 3.1 공통 지표

현재 directed 회귀는 정확성, 공정성 사례, FIFO 용량과 채널 word/bit 수를
제공한다. 아래 부하·지연 통계는 랜덤 장기 실행을 추가한 뒤 산출할 지표다.

- 처리량: `emitted events / active simulation time`
- 평균 지연: 입력 수용부터 마지막 전송 워드의 `valid && ready`까지 사이클 수
- 최악 지연과 p95/p99 지연
- 시간 분산: 지연의 표준편차
- 합치기율: `coalesced / generated`
- 최대 FIFO 점유율
- Jain 공정성 지수:
  `(sum(x_i)^2) / (N * sum(x_i^2))`

`generated`, `accepted`, `emitted` 중 무엇을 분모로 쓰는지 그래프마다 명시한다.

### 3.2 프로토콜 지표 (V2 평가의 핵심)

통신 방식을 바꾼 효과는 지연이나 면적이 아니라 여기서 드러난다.

- 채널 폭 (bit): V0/V1은 `ROW_W + COL_W`, V2는 `TAG_W + max(ROW_W, COL_W)`
- 워드/이벤트: `emitted words / emitted events`
- 비트/이벤트: `워드/이벤트 × 채널 폭`
- 평균 버스트 길이 k: `emitted COL words / emitted ROW_HEAD words`
- 채널 토글 수: 출력 핀의 실제 천이 횟수. 패드 전력의 직접 대리 지표
- 프로토콜 에러 카운트: 정상 시나리오에서 반드시 0

통합 회귀의 16×16 실측은 다음과 같다. V1-row와 V2는 같은 row batcher와 같은
accepted mask를 쓰므로 채널 포맷만 비교한다.

| 활성 열 k | V1-row words/bits | V2 words/bits | V2 bits/event |
| ---: | ---: | ---: | ---: |
| 1 | 1 / 8 | 2 / 12 | 12.000 |
| 2 | 2 / 16 | 3 / 18 | 9.000 |
| 3 | 3 / 24 | 4 / 24 | 8.000 |
| 4 | 4 / 32 | 5 / 30 | 7.500 |
| 8 | 8 / 64 | 9 / 54 | 6.750 |
| 16 | 16 / 128 | 17 / 102 | 6.375 |
| 합계 34 events | 34 / 272 | 40 / 240 | 7.059 |

`k=1,2`에서는 V2가 불리하고, `k=3`은 8 bit/event 손익분기점이며, `k>=4`부터
V2가 유리하다. 여기서 bits는 8-bit flat 주소 또는 6-bit framed word만 센
**payload-only** 값이다. `valid/ready`, 지연, 처리량, 토글과 에너지는 포함하지
않는다.

### 3.3 손실률 — 조건을 반드시 명시한다

sticky request 계약 때문에, 소스가 ack까지 request를 유지하는 현재 mode A
회귀에서는 loss를 정의하지 않았다. 같은 픽셀의 반복 이벤트 수도 1비트 req로
표현하지 못한다. 이 상태를 "세 버전 모두 무손실"이라고 쓰지 않는다.

따라서 손실률은 **소스가 멈추지 못하는 모드 B(시나리오 7)에서만** 측정하고,
표 제목에 조건을 적는다.

- 손실률: `dropped / generated` (mode B 구현 후에만)
- mode A에서는 FIFO level과 backpressure 수용 용량을 큐 압력의 증거로 쓴다
- coalesce 카운터가 생기기 전에는 합치기율도 수치로 보고하지 않는다

## 4. 합성 비교 조건

현재 표는 16×16 RTL을 동일 45nm Liberty, Genus 설정과 100MHz 클럭 제약으로
합성한 결과다. PVT, I/O delay, effort를 포함한 상세 조건이 다른 run은 이 표와
직접 비교하지 않는다.

| top | Cells | Cell area | WNS | Vectorless power |
| --- | ---: | ---: | ---: | ---: |
| V0 | 800 | 1095.084 | +5.0309ns | 7.63186µW |
| V1-flat-F0 | 1709 | 2512.674 | +3.9022ns | 31.8016µW |
| V1-flat-FIFO-D4 | 1819 | 2899.476 | +3.9022ns | 44.137µW |
| V1-row-F0 | 851 | 1438.794 | +5.6674ns | 19.9171µW |
| V2-F0 | 894 | 1483.938 | +5.6824ns | 20.1652µW |

표를 읽을 때도 비교 경계를 고정한다.

- V0 ↔ V1-flat-F0: fixed 대 round-robin 중재 비용
- V1-flat-F0 ↔ V1-flat-FIFO-D4: depth-4 FIFO 추가 비용
- V1-row-F0 ↔ V2-F0: 공통 row batcher 뒤의 채널 포맷 비용

V1-row/V2에는 event FIFO가 없으므로 D4 flat V1과의 차이를 프레임 포맷 하나의
효과로 해석할 수 없다.

## 5. PPA 해석 범위와 후속 계산

현재 확정할 수 있는 값은 cells, cell area, 10ns 제약에서의 WNS와 vectorless
power다. 모든 WNS가 양수이므로 100MHz timing은 만족하지만, 최소 period를
sweep하지 않았으므로 이를 Fmax 측정값으로 쓰지 않는다.

Power는 VCD/SAIF가 없는 합성 도구의 vectorless activity 추정이다. 따라서 현재
수치로 다음 항목을 주장하지 않는다.

- 실제 workload 평균 전력
- `평균 전력(W) / 처리율(events/s)`로 계산한 energy/event
- `처리율(events/s) / 면적`으로 계산한 area-throughput efficiency
- pad, 배선, clock tree를 포함한 post-layout 전력

후속 SAIF 실험을 할 때는 동일 요청·backpressure 구간, reset 제외 구간, 배열
크기와 시뮬레이션 길이를 고정한다. Vectorless 값과 SAIF 기반 값을 같은 power
열에 섞지 않는다.

## 6. 최종 그래프

현재 증거로 바로 만들 수 있는 그래프는 다음 세 가지다.

- 중재: 지속 요청 두 개에서 V0 service count `512/0`, V1-flat-F0 `256/256`
- 큐·PPA: 4절의 세 비교쌍별 cells, area, WNS, vectorless power
- 프로토콜: k 대비 words/event와 payload bits/event. `k=3` 손익분기점 표시

아래 그래프는 데이터가 더 생긴 뒤 추가한다.

- offered load 대비 throughput, 평균·p95·p99 latency
- FIFO depth 대비 mode-B loss, latency와 area
- 8×8/16×16/32×32 배열 크기별 합성 결과
- 랜덤·burst·hotspot별 출력 toggle과 SAIF power
- SAIF power와 실제 처리율을 결합한 energy/event

최종 표의 power 열은 반드시 `vectorless, pre-layout`으로 표시하고, bit/event
열은 `payload-only`로 표시한다.

## 7. 보고서에서 반드시 밝힐 한계

- 비동기 원형을 동기 valid/ready로 재정의했다.
- sticky 1비트 request는 pending 중 같은 픽셀의 추가 이벤트를 구분하지 못한다.
- FIFO 검증은 V1-flat D1/D3/D4에 한정되며 V1-row/V2는 F0이다.
- FIFO는 손실을 없애는 것이 아니라 유한한 burst를 시간축으로 펼친다.
- mode B와 drop/coalesce 계수가 없으므로 현재 손실률·합치기율을 주장하지 않는다.
- V2의 word-serial 프레임은 활동이 뭉치지 않으면 오히려 손해다.
- k sweep의 bit 수는 payload-only이며 제어선, 지연, 처리량, 토글 에너지를
  포함하지 않는다.
- 현재 power는 vectorless이고 모든 PPA 값은 pre-layout이다. 실제 배치배선 후
  전력과 다르며 activity 가정에 좌우된다.
- 채널 폭 감소 효과는 표준셀 면적이 아니라 패드·배선에서 나오므로, 합성
  단계의 area 리포트만으로는 온전히 드러나지 않는다.
