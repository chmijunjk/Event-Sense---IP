# RTL 사양서 초안

## 0. 이 문서의 범위 (2026-08-24 최종 구현 반영)

과제 문구는 "정보 전달 체계를 전통적인 AER 방식으로 분석하고 문제점 도출,
개선방법, 개선된 AER을 설계 방향 제시"다. 핵심 명사는 **통신 방식**이다.
중재 정책만 고치면 과제에 절반만 답하게 되므로, 이번 개정에서 전송 프레임
포맷 자체를 설계 대상으로 승격한다.

개념적으로는 V0(전통 중재), V1(공정한 중재·큐), V2(개선 프레임)의 세 단계지만,
최종 RTL은 변경 효과를 분리하기 위해 아래 다섯 top으로 측정한다.

| 측정 이름 | top | 중재·수용 | event FIFO | 전송 포맷 | 비교 목적 |
| --- | --- | --- | --- | --- | --- |
| V0 | `aer_v0_top` | lowest-index fixed, 1-entry | F0 | flat 주소 | starvation 기준선 |
| V1-flat-F0 | `aer_v1_top` | 256-way round-robin, 1-entry | F0 | flat 주소 | 중재 정책 효과 |
| V1-flat-FIFO-D4 | `aer_v1_fifo_top` | flat round-robin, 1-entry | D4 | flat 주소 | 큐 추가 비용 |
| V1-row-F0 | `aer_v1_row_top` | round-robin row batcher | F0 | flat burst | V2의 공정한 프로토콜 기준선 |
| V2-F0 | `aer_v2_top` | 같은 row batcher | F0 | word-serial 프레임 | 프레임 포맷 효과 |

V1-flat의 FIFO는 depth 1, 3, 4를 기능 검증했고 PPA에는 D4를 사용했다.
**FIFO 실험은 V1-flat 경로에만 붙였다. V1-row와 V2는 모두 FIFO depth 0이다.**
따라서 아래 세 비교 경계를 섞지 않는다.

1. 중재: V0 대 V1-flat-F0
2. 큐 비용: V1-flat-F0 대 V1-flat-FIFO-D4
3. 프로토콜: 공통 `aer_row_batcher`를 쓰는 V1-row-F0 대 V2-F0

최종 XSim·Xcelium 회귀와 100MHz Genus 합성은 모두 이 경계로 완료했다. V1
8월 9일과 V2 8월 16일은 처음 세운 내부 마감선이었고, 실제 제출 기한은 8월
28일이다.

## 1. 기본 파라미터

- `N_ROWS = 16`, `N_COLS = 16`
- `ROW_W = $clog2(N_ROWS)`, `COL_W = $clog2(N_COLS)`
- RTL 지원 범위: power-of-two 정사각 배열 8×8, 16×16, 32×32
- 현재 회귀·PPA 기준: 16×16
- FIFO 실제 검증: V1-flat depth 1, 3, 4. Genus 대표값은 depth 4
- FIFO depth 8, 16과 V1-row/V2의 FIFO 통합은 후속 범위
- 이벤트 payload: row, column
- ON/OFF polarity: 1차 필수 아님. 넣는다면 tag가 아니라 payload 최상위 1비트로
  붙여 프레임 문법을 건드리지 않는다.

## 2. 입력 모델

입력은 `N_ROWS*N_COLS`비트 평탄 request 벡터다. index
`row*N_COLS+col`은 주소 `{row, col}`에 대응하며, 소스는 해당 `req_ack`이 나온
클럭 에지까지 request를 유지한다.

- V0/V1-flat의 `req_ack`은 한 번에 한 비트다. `!aer_valid || aer_ready`일 때
  요청을 1-entry 출력 stage에 수용하며, downstream 전송 완료가 아니라 **stage
  수용 시점**을 뜻한다. 같은 에지의 consume-and-replace를 허용한다.
- V1-row/V2의 `aer_row_batcher`는 선택한 한 행의 mask를 snapshot한다.
  `batch_valid && batch_ready` 에지에서 그 mask만 multi-hot `req_ack`으로 내보내며,
  라운드로빈 행 포인터도 그때 전진한다.
- 모든 출력과 batch/frame 상태는 stall 동안 안정적이다.
- 동기 active-high reset은 출력 stage, FIFO, pending batch와 진행 중 frame을
  폐기한다. reset 전에 수용됐지만 아직 전송되지 않은 항목의 보존은 보장하지 않는다.

현재 1비트 request는 같은 픽셀의 반복 이벤트 수와 발생 시각을 표현하지 못한다.
pending 중 추가 이벤트는 소스 쪽에서 합쳐진 것으로 보이며, coalesce 카운터와
소스가 멈추지 못하는 모드 B는 아직 구현하지 않았다. 따라서 현재 결과를
일반적인 무손실 보장이나 mode-B 손실률로 해석하지 않는다.

## 3. V0 / V1 출력 인터페이스 (flat 주소)

- `aer_valid` : 출력 워드가 유효함
- `aer_ready` : 수신기가 받을 수 있음
- `aer_addr[ROW_W+COL_W-1:0]` = `{row, col}`
- 전송 완료 조건: `aer_valid && aer_ready`
- `aer_ready=0`인 동안 `aer_valid`와 `aer_addr`은 변하지 않는다

16×16 기준 채널 폭 8비트, 이벤트당 1워드.

V0는 가장 낮은 flat index를 고르는 고정 우선순위다. V1-flat은 마지막 수용
위치 다음부터 탐색하는 라운드로빈이고, 포인터는 요청을 stage에 수용한 에지에
전진한다. 둘 다 stall 중 출력 주소를 고정하는 1-entry elastic stage를 쓴다.

`aer_v1_fifo_top`은 V1-flat의 1-entry stage 뒤에 parameterized
`aer_event_fifo`를 붙인다. 따라서 FIFO depth D 구성은 backpressure 중 FIFO의 D개와
arbiter stage의 1개, 총 D+1개의 이미 수용된 주소를 보관할 수 있다. D1/D3/D4의
full, empty, 동시 pop/push와 reset을 검증했다.

## 4. V2 개선 AER 프레임 포맷

### 4.1 설계 근거

전통 AER은 이벤트마다 행 주소와 열 주소를 함께 실어 보낸다. 그런데 신경 활동은
공간적으로 뭉쳐 일어나므로, 같은 행에서 연달아 나가는 이벤트들은 행 주소를 매번
다시 보낼 필요가 없다. 행 주소를 한 번 보내고 그 행의 활성 열들을 연달아 보내면
행 주소 비용이 버스트 길이만큼 상각된다. 동시에 채널 폭을 행·열 중 넓은 쪽
하나에 맞출 수 있어 패드 수가 줄어든다.

### 4.2 채널 정의

```
채널 폭 W = TAG_W + DATA_W
TAG_W  = 2
DATA_W = max(ROW_W, COL_W)          // 16×16이면 4
W      = 6                          // V0/V1의 8비트 대비 25% 감소
```

| tag | 이름 | data 필드 | 의미 |
| --- | --- | --- | --- |
| `00` | `ROW_HEAD` | row 주소 | 이후 나오는 열들이 속한 행 |
| `01` | `COL` | col 주소 | 해당 행의 활성 열. 뒤에 열이 더 있음 |
| `10` | `COL_LAST` | col 주소 | 해당 행의 마지막 활성 열. 버스트 종료 |
| `11` | `REPEAT` | 예약 | 향후 coalesce 확장용. 현재 MVP에서는 송신하지 않으며 수신 시 프로토콜 오류 |

### 4.3 프레임 문법

현재 MVP 문법은 다음과 같다.

```
frame   ::= ROW_HEAD col_seq
col_seq ::= { COL } COL_LAST
```

`REPEAT`는 포맷 공간만 예약했다. 현재 `aer_frame_tx`는 이를 만들지 않고,
`aer_frame_rx`는 이를 받으면 에러 카운터를 올린 뒤 진행 중 프레임을 폐기한다.
coalesce 의미와 복구 규칙을 확정하기 전까지 정상 문법에 포함하지 않는다.

한 행에 활성 열이 하나면 `ROW_HEAD` + `COL_LAST` 두 워드가 나간다. 열이 k개면
`1 + k`워드다. 이벤트당 평균 워드 수는 `(1 + k) / k`이며, `k = 1`이면 2워드로
오히려 손해, `k = 4`면 1.25워드, `k = 16`이면 1.06워드다.

**이 손익분기점이 V2의 핵심 실험 결과다.** 활동이 얼마나 뭉쳐야 word-serial이
이득인지를 그래프 한 장으로 보이면 그것이 곧 "개선된 AER 설계 방향 제시"의
근거가 된다. 손해 구간이 존재한다는 사실을 숨기지 말고 그대로 보고한다.

최종 V2 송신 경로는 아래처럼 통합했다.

```
flat req -> aer_row_batcher -> {row, col_mask} -> aer_frame_tx
```

`aer_row_batcher`는 라운드로빈으로 한 행을 고르고 그 행의 pending mask 전체를
snapshot한다. `aer_frame_tx`는 set된 열을 낮은 번호부터 내보내며 마지막 열에
`COL_LAST`를 붙인다. V1-row는 같은 batcher 뒤에 `aer_flat_burst_tx`를 연결해 각
이벤트를 flat 주소로 보낸다. 이 공통 전단 덕분에 V1-row와 V2의 차이는 채널
포맷뿐이다. 두 경로 모두 F0이며 event FIFO는 없다.

### 4.4 채널 비용 비교 (16×16, 이벤트 1건 기준)

공통 batcher에 같은 row mask를 넣은 통합 회귀 실측은 다음과 같다.

| 활성 열 k | V1-row words | V1-row payload bits | V2 words | V2 payload bits | V2 bits/event |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 8 | 2 | 12 | 12.000 |
| 2 | 2 | 16 | 3 | 18 | 9.000 |
| 3 | 3 | 24 | 4 | 24 | 8.000 |
| 4 | 4 | 32 | 5 | 30 | 7.500 |
| 8 | 8 | 64 | 9 | 54 | 6.750 |
| 16 | 16 | 128 | 17 | 102 | 6.375 |
| 합계 34 events | 34 | 272 | 40 | 240 | 7.059 |

따라서 `k=3`은 flat 8 bit/event와 같은 손익분기점이고, `k>=4`부터 V2가
payload 비트/이벤트 기준으로 엄격히 이득이다. V2의 2-bit tag는 6-bit word에
포함했지만 `valid/ready` 제어선, 프레이밍 지연, 처리량과 에너지는 이 표에
포함하지 않았다. 이는 **payload-only 채널 비용**이며 pad·배선 에너지 결과가 아니다.

### 4.5 공정성 규칙

행을 하나 골라 버스트로 내보낸 뒤에는, 요청 중인 다른 행이 모두 한 번씩
서비스되기 전까지 같은 행을 다시 선택하지 않는다. 이 규칙이 없으면 활동이 많은
행이 채널을 독점한다. 기다리는 동안 그 행에 이벤트가 더 쌓이면 다음 차례의
버스트가 길어져 효율이 오히려 올라간다.

현재 RTL은 accepted batch의 다음 행부터 wrap-around 탐색한다. directed 통합
회귀에서 요청 행 `0,4,8,15`가 반복될 때 서비스 순서
`0,4,8,15,0,4,8,15`를 확인했다.

### 4.6 수신 측

`aer_frame_rx`는 tag를 보고 상태를 유지한다. `ROW_HEAD`를 받으면 현재 행
레지스터를 갱신하고, `COL` / `COL_LAST`를 받으면 `{현재 행, 받은 열}`을 복원해
출력한다. `ROW_HEAD` 없이 `COL`이 먼저 오거나 `COL_LAST` 없이 다음 `ROW_HEAD`가
오면 프로토콜 위반으로 에러 카운터를 올린다. 이 카운터가 강건설계 항목의
증거가 된다.

malformed 회귀는 잘못된 tag 순서, 주소 범위와 재동기화를 포함한 오류 9건을
검출했고, 오류 프레임을 폐기한 뒤 정상 이벤트 8건을 복원했다. RX 출력 stall
중 안정성도 함께 확인했다.

## 5. 실제 모듈 구성

| 모듈 | 역할 | 최종 상태 |
| --- | --- | --- |
| `aer_flat_core` | fixed/RR flat 중재, 1-entry elastic output | V0·V1-flat 공통 |
| `aer_v0_top`, `aer_v1_top` | fixed V0와 RR V1-flat-F0 wrapper | 합성·회귀 완료 |
| `aer_event_fifo`, `aer_v1_fifo_top` | parameterized flat 주소 FIFO | D1/D3/D4 회귀, D4 합성 완료 |
| `aer_row_batcher` | 한 행 mask snapshot, row RR, multi-hot ack | V1-row·V2 공통 |
| `aer_flat_burst_tx`, `aer_v1_row_top` | mask를 오름차순 flat 주소로 직렬화 | V1-row-F0 합성·회귀 완료 |
| `aer_frame_tx`, `aer_v2_top` | `ROW_HEAD`/`COL`/`COL_LAST` 프레임 송신 | V2-F0 합성·회귀 완료 |
| `aer_frame_rx` | 주소 복원, malformed 검출·재동기화 | 정상·오류 회귀 완료 |
| self-checking TB | flat/FIFO/codec/통합/malformed 검증 | XSim·Xcelium 최종 회귀 PASS |

## 6. 100MHz Genus 결과

16×16, 동일 45nm Liberty와 100MHz 제약에서 얻은 pre-layout 결과다.

| top | Cells | Cell area | WNS | Vectorless power |
| --- | ---: | ---: | ---: | ---: |
| V0 | 800 | 1095.084 | +5.0309ns | 7.63186µW |
| V1-flat-F0 | 1709 | 2512.674 | +3.9022ns | 31.8016µW |
| V1-flat-FIFO-D4 | 1819 | 2899.476 | +3.9022ns | 44.137µW |
| V1-row-F0 | 851 | 1438.794 | +5.6674ns | 19.9171µW |
| V2-F0 | 894 | 1483.938 | +5.6824ns | 20.1652µW |

V0/V1-flat-F0는 중재 정책, V1-flat-F0/D4는 FIFO 비용,
V1-row-F0/V2-F0는 채널 포맷만 비교한다. 서로 다른 경계의 면적·전력을 한 단계의
개선 효과로 합쳐 해석하지 않는다. Power는 VCD/SAIF가 없는 vectorless 추정이며,
clock tree·배선·pad가 없는 pre-layout 값이다.

## 7. 검증 완료 조건과 남은 범위

최종 XSim·Xcelium 회귀에서 다음 조건을 확인했다.

- accepted 이벤트의 중복·유령·누락이 없고 주소가 정확히 복원된다.
- 모든 valid/data/tag/address 출력은 대응 ready가 0인 동안 안정적이다.
- V0 starvation과 V1-flat의 라운드로빈 공정성을 directed test로 재현했다.
- FIFO D1/D3/D4의 용량, full/empty, 동시 pop/push와 reset recovery가 맞다.
- V1-row/V2의 multi-hot ack은 요청의 부분집합이며 한 행에만 속한다.
- 공통 row RR 순서, 오름차순 열, sparse mask `0x8000`, `0x8421`, `0xA55A`,
  세 단계 backpressure와 전송 중 reset 후 clean recovery를 확인했다.
- V2 정상 프레임은 RX에서 원본 주소로 복원되고 malformed 오류 9건은 검출·폐기 후
  재동기화된다.

소스 mode B의 overflow/loss, 반복 이벤트 계수, coalesce/REPEAT 의미와
V1-row/V2 event FIFO는 구현하지 않았다. 이 항목들은 현재 완료 조건이 아니라
후속 확장이다.

## 8. 명시할 한계

- 고전 비동기 AER 트랜지스터 회로를 복제한 것이 아니라, 다중 요청·공유 채널
  문제를 합성 가능한 동기 valid/ready 마이크로아키텍처로 재정의했다.
- sticky 1비트 request는 pending 중 같은 픽셀에 다시 생긴 이벤트를 구분하지
  못하며, 현재 회귀는 소스가 ack까지 request를 유지한다는 계약에 의존한다.
- FIFO 실험은 V1-flat에만 해당한다. V1-row/V2는 F0이므로 큐가 있는 최종
  V1/V2 전체 시스템의 PPA나 손실 특성을 뜻하지 않는다.
- 4.4절 bit 수는 payload-only다. `valid/ready`, 프레이밍 지연, 처리량과 실제
  I/O 토글 에너지를 포함하지 않는다.
- 6절 power는 vectorless이고 모든 수치는 pre-layout이다. 표준셀 area/power를
  실제 pad·배선·clock-tree·post-layout 에너지로 확대 해석하지 않는다.
- 채널 폭 감소 효과는 pad·배선에서 크게 나타날 수 있으므로 표준셀 합성 area만으로
  개선 효과 전체를 판단하지 않는다.
