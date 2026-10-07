# 공정성과 공간 버스트 효율을 분리한 동기식 AER 통신 구조 설계

## 16×16 Bio-mimic Neuron Event Readout의 V0/V1/V2 RTL·검증·Genus 비교

**팀 NEXUS · 1차 과제 보고서 내용 초안**

---

## 요약

Address-Event Representation(AER)은 다수의 이벤트 발생원이 공유 통신 채널을 통해 자신의 주소를 전달하는 방식이다. 이벤트가 희소할 때에는 픽셀 또는 뉴런의 상태 전체를 주기적으로 읽지 않고 발생한 사건만 전송할 수 있다는 장점이 있다. 그러나 여러 발생원이 동시에 요청하면 중재가 필요하고, 고정 우선순위 중재는 특정 발생원을 장기간 배제할 수 있다. 또한 인접 이벤트가 같은 행에 모여도 매 이벤트마다 전체 행·열 주소를 반복하는 평면 주소 방식은 공간적 상관성을 활용하지 못한다.

본 과제에서는 이 두 문제를 한 번에 섞어 평가하지 않고, **중재 공정성**과 **전송 표현 효율**을 단계적으로 분리하였다. 첫째, V0와 V1-flat은 동일한 8-bit 평면 주소 형식과 동일한 출력 보유 단계를 유지한 채 중재기만 고정 우선순위에서 라운드로빈으로 바꾸었다. 포화된 두 요청원을 대상으로 한 지향성 시험에서 V0는 낮은 주소를 512회 서비스하는 동안 피해 주소를 0회 서비스하여 `512/0`의 기아 상태를 보였고, V1은 `256/256`으로 균등 서비스하였다. 해당 조건에서 두 요청원에 대한 Jain 공정성 지수는 각각 0.5와 1.0이다.

둘째, 전송 표현만 공정하게 비교하기 위해 V1-row와 V2가 동일한 라운드로빈 행 배처(row batcher)를 공유하도록 설계하였다. V1-row는 배처가 만든 동일 행 마스크를 8-bit `{row, col}` 단어들의 열로 전송하고, V2는 6-bit 태그 단어로 `ROW_HEAD` 한 번과 열 토큰들을 전송한다. 같은 행에 이벤트가 `k`개 있을 때 V2의 payload bits/event는 `6(k+1)/k = 6 + 6/k`이다. 측정한 `k=1,2,3,4,8,16`에서 각각 `12, 9, 8, 7.5, 6.75, 6.375 bit/event`였으며, V1-row의 8 bit/event와 비교하면 `k=3`에서 손익분기이고 정수 `k≥4`에서 엄격한 이득이 발생한다. 총 34개 이벤트를 묶은 회귀 사례에서는 V1-row 272 bit 대비 V2 240 bit로 payload가 11.765% 감소하였다.

RTL 기능은 AMD Vivado 2026.1 XSim과 Cadence Xcelium 23.09-s013의 두 시뮬레이터에서 같은 다섯 회귀군을 통과하였다. 100 MHz 합성은 Cadence Genus 23.14-s090_1과 제공된 45 nm demo Liberty를 사용하였다. 공통 행 배처를 포함한 protocol-only 경계에서 V1-row-F0 대비 V2-F0는 셀 수 851→894(+5.053%), 면적 1438.794→1483.938 µm²(+3.138%), vectorless 전력 19.9171→20.1652 µW(+1.246%)였다. 두 설계 모두 100 MHz setup을 만족했으며, 별도 재합성 sweep의 최고 시험점 3.0 ns(333.3 MHz)에서도 TNS 0, violating path 0으로 통과했다.

이 결과의 의미는 제한적이면서도 명확하다. 본 설계는 고전적 비동기 AER 회로를 트랜지스터 수준에서 복제한 것이 아니라, 공유 채널의 주소 중재 문제를 합성 가능한 동기식 RTL로 재해석한 것이다. 전력은 activity annotation이 없는 vectorless 추정이며, 결과는 배치·배선 전이고, 사용한 demo Liberty의 timing table도 2×2라서 절대 PPA나 실리콘 성능을 주장하지 않는다. 통신 효율 역시 payload-only 지표이다. 따라서 본 보고서는 “최종 칩 성능”보다 **재현 가능한 비교 경계, 기능적 정확성, 기아 제거, 그리고 버스트 길이에 따른 정량적 전송 이득**을 1차 성과로 제시한다.

**핵심어:** Address-Event Representation, round-robin arbitration, starvation, spatial burst, ready/valid, RTL, Genus

---

## 1. 전통 AER의 분석과 문제 정의

### 1.1 사건 기반 읽기의 목적

프레임 기반 센서는 활동 여부와 무관하게 전체 배열을 일정 주기로 읽는다. 반면 사건 기반 시스템은 특정 픽셀 또는 뉴런에서 변화가 발생했을 때 해당 발생원의 식별자, 즉 주소를 전송한다. 발생 빈도가 낮으면 불필요한 샘플 전송을 줄일 수 있고, 여러 발생원이 하나의 링크를 시간 다중화하여 사용할 수 있다. AER 관련 선행연구는 이러한 주소 사건을 칩 간에 전달하기 위한 중재, 링크 대역폭, 큐잉, 버스트 전송 및 계층적 중재 구조를 다루어 왔다[1]–[7]. 이벤트 카메라 역시 밝기 변화 사건을 비동기적으로 출력하는 대표적인 응용이다[8], [9].

그러나 “이벤트만 보낸다”는 사실만으로 공유 링크가 자동으로 공정하거나 효율적인 것은 아니다. 동일 시점에 여러 요청이 대기하면 누가 먼저 링크를 사용할지 정해야 하며, 주소의 공간적 상관성을 전송 형식이 활용하지 않으면 같은 상위 주소 비트를 계속 반복하게 된다. 본 과제는 16×16 발생원 배열을 대상으로 다음 두 질문을 분리한다.

1. 동일한 평면 주소 링크에서 고정 우선순위 중재를 라운드로빈으로 바꾸면 기아가 실제로 제거되는가?
2. 동일한 이벤트 집합과 동일한 행 선택 배처를 사용할 때, 행 주소를 한 번만 보내는 프레임 표현은 어느 버스트 길이부터 평면 주소보다 payload가 작아지는가?

### 1.2 문제 A: 고정 우선순위와 기아

고정 우선순위 중재기는 조합 구조가 단순하고 선택 결과가 결정적이다. 하지만 높은 우선순위 요청이 계속 다시 발생하면 낮은 우선순위 요청은 대기 시간이 무한히 늘어날 수 있다. 평균 처리량이 충분하더라도 개별 요청원의 서비스 보장이 없다면 센서 위치에 따라 정보 손실 또는 지연 편향이 생긴다. 따라서 본 과제의 V0→V1 변화는 전송 부호화가 아니라 **중재 정책만의 변화**로 제한하였다.

### 1.3 문제 B: 평면 주소의 반복

16×16 배열에서 한 이벤트의 좌표는 행 4 bit와 열 4 bit, 총 8 bit로 표현할 수 있다. 같은 행에서 여러 열이 동시에 또는 짧은 시간에 활성화되어도 평면 형식은 매 이벤트마다 행 4 bit를 반복한다. 예를 들어 한 행의 네 열에서 이벤트가 발생하면 payload는 `4 events × 8 bit = 32 bit`이다. 행 주소를 한 번 공유하고 각 열만 이어 보내면 공간적 중복을 줄일 수 있지만, 프레임 헤더가 추가되므로 이벤트가 하나뿐일 때에는 오히려 비효율적일 수 있다. 따라서 “압축된다”는 정성적 표현보다 버스트 길이 `k`에 따른 정확한 손익분기를 제시해야 한다.

### 1.4 본 과제의 평가 원칙

중재기, 버퍼, 배처, 프로토콜을 동시에 바꾸고 V0와 V2만 비교하면 면적 또는 전력 차이의 원인을 특정할 수 없다. 이에 따라 다음 네 비교축을 둔다.

- **중재기 비교:** V0와 V1-flat-F0. 주소 폭, 출력 방식, 명시적 FIFO 유무는 같고 중재 정책만 다르다.
- **큐 비용 비교:** V1-flat-F0와 V1-flat-FIFO-D4. 중재와 주소 형식은 같고 명시적 FIFO만 추가한다.
- **프로토콜 비교:** V1-row-F0와 V2-F0. 동일한 행 배처와 같은 입력 이벤트 집합을 사용하고 직렬화 형식만 다르다.
- **구조 맥락 비교:** V1-flat-F0와 V1-row-F0. 합성 구조의 차이를 관찰할 수 있으나, 입력 선택 단위와 내부 상태가 달라 protocol-only 결론에는 사용하지 않는다.

이 분리는 본 보고서의 모든 결과 해석에 적용된다.

---

## 2. 설계 가정과 평가 범위

### 2.1 동기식 재해석

본 RTL은 고전적 비동기 AER의 request/acknowledge 회로, 지연 불감 코딩, 아날로그 픽셀 인터페이스 또는 비동기 물리 링크를 그대로 구현하지 않는다. 대신 다수 발생원이 공유 주소 채널을 경쟁한다는 핵심 문제를 다음과 같이 **동기식으로 재해석**하였다.

- 모든 상태는 단일 `clk`의 상승 에지에서 갱신된다.
- `rst`는 동기식 active-high reset이다.
- 발생원은 이벤트를 나타내는 `req[255:0]`를 올리고, 해당 비트의 `req_ack`가 샘플될 때까지 요청을 유지한다.
- `req_ack`가 발생한 뒤에도 같은 `req`가 계속 1이면, 다음 서비스 기회의 새로운 이벤트로 해석한다.
- 송신 출력은 `valid/ready` 계약을 사용한다. `valid=1, ready=0`인 stall 동안 payload는 안정적으로 유지된다.

따라서 본 결과를 “비동기 AER 링크의 물리 구현 성능”으로 확대 해석해서는 안 된다. 비교 대상은 동일한 동기식 인터페이스 아래의 중재 및 부호화 구조이다.

### 2.2 배열과 이벤트 의미

기본 배열 크기는 `N_ROWS=16`, `N_COLS=16`이며 총 256개 발생원을 갖는다. MVP 이벤트는 `(row, col)` 좌표만 포함한다. 극성, 타임스탬프, 이벤트 강도, 센서 보정 정보는 포함하지 않는다. 동일 위치에서 ack 전에 여러 사건이 발생하는 경우를 여러 개로 세는 깊은 source-side queue도 범위 밖이다. 요청 비트는 sticky pending 상태이므로, 한 pending 구간 안에서 같은 픽셀의 중복 사건이 합쳐질 수 있다. 그러한 손실을 방지해야 하는 응용에서는 각 발생원 앞단에 카운터 또는 FIFO가 필요하다.

### 2.3 F0와 FIFO 표기의 의미

본 보고서의 `F0`는 **추가로 인스턴스화한 명시적 이벤트 FIFO의 깊이가 0**임을 뜻한다. ready/valid 출력의 안정성을 위한 1-entry 보유 단계까지 제거했다는 뜻은 아니다. V0와 V1-flat의 core는 stall 중 주소를 보존하는 한 단계 출력 레지스터를 갖는다. V1-flat-FIFO-D4는 이 보유 단계 앞에 깊이 4의 명시적 FIFO를 추가하므로 backpressure 상태에서의 총 내부 보유 가능량은 5 events이다.

V1-row-F0와 V2-F0 역시 명시적 FIFO를 사용하지 않는다. 이 두 구조의 검증 결과를 FIFO가 있는 결과로 표현하지 않는다. 별도의 V1-flat FIFO 시험에서만 깊이 1, 3, 4가 기능적으로 증명되었다. 깊이 8 또는 16에 대한 통과 주장은 하지 않는다.

### 2.4 측정 경계

PPA top의 경계는 입력 pending 상태, 중재/행 배처, 직렬화기 및 송신 ready/valid 인터페이스까지이다. V2 수신기는 종단간 기능 검증에는 사용했지만 V2 PPA top에는 포함하지 않았다. pad, ESD, PHY, CDC, 실제 센서 front-end, clock tree, 배치·배선 기생, off-chip 링크 종단은 제외된다. 이 **transmitter-only, pre-layout** 경계는 본문의 주 PPA 비교 수치에 적용되며, §9.6의 RX 단독 합성값은 별도 참고치로 구분한다.

통신량은 payload 단어의 bit 수만 센다. `valid`, `ready`, 외부 handshake 배선, idle cycle, 재전송, 프레임 간 공백, pad/PHY 오버헤드는 payload 계산에 포함하지 않는다. 그러므로 payload 감소율을 그대로 링크 에너지 감소율이나 시스템 처리량 증가율로 치환하지 않는다.

---

## 3. V0, V1, V2 구조

![그림 1. V0, V1-flat, V1-row, V2의 구조와 공정 비교 경계](assets/architecture_comparison.png)

**그림 1.** V0→V1-flat은 중재 정책만 비교하고, V1-row→V2는 공통 행 배처 이후의 직렬화 프로토콜만 비교한다. 그림의 F0는 명시적 FIFO가 없음을 뜻한다.

### 3.1 V0: 고정 우선순위 평면 주소 송신기

V0는 256-bit sticky request 집합에서 고정 우선순위로 한 요청을 선택한다. 선택된 인덱스는 8-bit `{row[3:0], col[3:0]}`로 출력된다. 하위 인덱스가 계속 요청하면 상위 인덱스가 선택되지 않을 수 있다. 출력에는 1-entry 보유 단계가 있어 downstream stall 동안 주소와 `valid`를 보존한다. V0의 역할은 단순 기준점이며, 기아가 가능한 정책을 기능 오류 없이 구현한 baseline이다.

### 3.2 V1-flat-F0: 라운드로빈 평면 주소 송신기

V1-flat-F0는 V0와 같은 256-bit 입력, 같은 8-bit 주소, 같은 보유 단계, 같은 ready/valid 계약을 사용한다. 차이는 마지막으로 서비스한 위치 다음부터 탐색하는 256-way 라운드로빈 중재기이다. 포인터 끝을 넘으면 인덱스 0으로 wrap한다. 출력이 소비되는 주기에 다음 요청을 받아 보유 단계를 교체할 수 있도록 consume/replace 동작도 검증하였다.

이 구조는 V0와의 중재 공정성 및 중재 비용 비교에 사용된다. “V1”이라는 이름이 붙더라도 다음 절의 행 배처형 V1-row와는 내부 선택 경계가 다르므로 둘을 혼동하지 않는다.

### 3.3 V1-flat-FIFO-D4: 명시적 큐가 있는 평면 주소 송신기

V1-flat-FIFO-D4는 V1-flat 라운드로빈 core 뒤에 주소 FIFO를 둔다. 기본 평가 깊이는 4이며, core의 한 단계 보유 레지스터와 합쳐 최대 5개 이벤트를 내부에 보유할 수 있다. FIFO가 full인 주기에도 pop과 push가 동시에 가능하도록 설계하여 처리 가능한 교체 기회를 잃지 않는다. 이 변형은 burst 흡수 능력의 대가로 필요한 셀, 면적, vectorless 전력 증가를 분리하기 위한 것이다.

### 3.4 공통 행 배처

V1-row와 V2 앞단에는 같은 `aer_row_batcher`가 위치한다. 배처는 16×16 sticky pending map을 유지하며, 라운드로빈으로 대기 중인 행을 선택한다. 선택한 행의 모든 pending 열을 하나의 16-bit mask로 snapshot한다. batch가 downstream에 수락될 때 `req_ack`는 snapshot된 행의 해당 열들에 대해서만 multi-hot으로 발생한다. stall 동안에는 선택한 row와 mask가 변하지 않는다.

행 탐색은 현재 라운드로빈 시작점부터 끝까지 본 뒤 처음으로 wrap하는 정적 suffix scan 방식이다. batch가 수락되면 행 포인터가 전진한다. 직렬화기가 현재 batch를 보내는 동안 다음 batch를 미리 가져오지 않으므로, 기다리는 행의 이벤트가 더 긴 공간 버스트로 모일 수 있다. 이 동작은 payload 효율에 유리할 수 있지만 추가 대기시간을 만들 수 있으므로, 향후 prefetch 구조와의 latency 비교가 필요하다.

### 3.5 V1-row-F0: 공통 batch를 평면 주소로 직렬화

V1-row-F0는 행 배처가 제공한 `(row, col_mask)`를 받아 mask의 set bit를 낮은 열부터 순서대로 꺼낸다. 각 이벤트는 여전히 8-bit `{row, col}` 한 단어로 출력된다. 즉 배처는 V2와 같지만 링크 표현은 이벤트별 전체 좌표를 반복한다. 이 구조가 V2의 protocol-only 기준선이다.

### 3.6 V2-F0: 행 헤더 기반 프레임 송신기

V2-F0는 동일한 `(row, col_mask)` snapshot을 6-bit 프레임 단어로 직렬화한다. 먼저 행을 나타내는 `ROW_HEAD`를 한 번 보내고, 활성 열들을 오름차순으로 전송한다. 마지막 열은 `COL_LAST` tag로 표시한다. 수신기는 프레임을 다시 개별 `(row, col)` 이벤트로 복원하며, 잘못된 tag 순서나 범위 밖 필드를 error counter로 기록하고 재동기화한다. 수신기는 검증용 종단에 포함되지만 앞서 밝힌 대로 송신 PPA에는 포함되지 않는다.

| 구조 | 입력 선택 | 링크 payload | 명시적 FIFO | 주 비교 목적 |
|---|---|---:|---:|---|
| V0 | 256-way fixed priority | 8-bit flat address/event | F0 | 기아 baseline |
| V1-flat-F0 | 256-way round-robin | 8-bit flat address/event | F0 | arbitration-only 비교 |
| V1-flat-FIFO-D4 | 256-way round-robin | 8-bit flat address/event | depth 4 | queue 비용 비교 |
| V1-row-F0 | common row batcher | 8-bit flat address/event | F0 | V2 protocol baseline |
| V2-F0 | common row batcher | 6-bit tagged frame words | F0 | spatial-burst protocol |

---

## 4. 공통 row batcher와 비교 경계

### 4.1 왜 공통 배처가 필요한가

V2의 이득을 V1-flat과 직접 비교하면 행 단위 snapshot, 256-way 중재 로직의 변화, 내부 pending map, 직렬화 방식의 효과가 모두 섞인다. 따라서 V1-row를 별도로 두어 V2와 동일한 pending map, 동일한 행 라운드로빈, 동일한 row/mask snapshot, 동일한 batch ready/valid 경계를 사용하게 했다. batch 이후에 V1-row는 8-bit flat word를, V2는 6-bit tagged word를 만든다. 이 경계에서 관찰되는 차이만 protocol cost/benefit로 해석한다.

### 4.2 동일 입력 집합 보장

두 DUT는 같은 요청 자극을 독립적으로 받고, testbench는 각 DUT의 ack와 output stream을 별도로 추적한다. 배처가 batch를 수락할 때의 multi-hot ack가 snapshot mask와 정확히 일치하는지 검사한다. 출력 scoreboard는 전송된 이벤트를 입력 기대 집합과 대조하여 누락, 중복, 유령 이벤트, 좌표 불일치를 모두 오류로 처리한다. 따라서 단순히 두 설계의 단어 수만 같거나 다른 것을 보는 것이 아니라, **같은 의미의 이벤트 집합을 모두 전달했다는 조건 아래** payload를 센다.

### 4.3 비교 가능 항목과 비교 불가 항목

V1-row-F0와 V2-F0 사이에서 직접 비교 가능한 항목은 다음과 같다.

- 같은 batch에 대한 payload 단어 수와 bit 수
- 공통 배처를 포함한 송신 top의 셀 수, 조합/순차 면적 및 총 면적
- 같은 합성 조건에서의 setup slack과 vectorless 전력
- stall, reset, sparse mask에서의 기능적 정확성

반면 아래 항목은 현재 근거만으로 직접 비교하지 않는다.

- 실제 pad 토글 및 링크 에너지
- 배치·배선 이후의 최대 동작주파수와 전력
- 비동기 AER 구현 대비 지연 또는 에너지
- 센서 입력 통계 전체에 대한 평균 압축률
- 수신기를 포함한 end-to-end PPA

### 4.4 구조 비교 수치의 해석

V1-flat-F0와 V1-row-F0 사이의 합성 차이는 유용한 구조적 관찰이지만 protocol-only 결과가 아니다. 실제로 V1-row는 V1-flat보다 셀, 면적, vectorless 전력이 작게 합성되었다. 이는 행 단위 선택과 mask 직렬화로 논리 구조가 크게 달라진 결과이며 “8-bit 평면 주소보다 행 배처 자체가 항상 싸다”거나 “V2 protocol이 해당 감소를 만들었다”는 뜻이 아니다. 본 보고서의 V2 증분 비용은 오직 V1-row-F0→V2-F0에서 계산한다.

---

## 5. 전송 프로토콜과 인터페이스 계약

### 5.1 평면 주소 형식

V0, V1-flat, V1-flat-FIFO 및 V1-row는 한 이벤트를 다음 8-bit payload로 전송한다.

```text
flat_word[7:0] = {row[3:0], col[3:0]}
```

각 word가 완전한 좌표이므로 별도의 프레임 상태가 필요하지 않다. 반면 동일 행 이벤트에서도 `row`가 반복된다.

### 5.2 V2 6-bit 단어 형식

V2의 한 단어는 2-bit tag와 4-bit data로 구성된다.

```text
frame_word[5:0] = {tag[1:0], data[3:0]}
```

| tag | 이름 | data 의미 | 수신 동작 |
|---:|---|---|---|
| `00` | `ROW_HEAD` | row index | 새 프레임 시작, 현재 row 저장 |
| `01` | `COL` | col index | 현재 row의 중간 이벤트 출력 |
| `10` | `COL_LAST` | 마지막 col index | 이벤트 출력 후 프레임 종료 |
| `11` | `REPEAT` | 예약 | 현재 구현에서는 protocol error 및 abort |

정상 문법은 다음과 같다.

```text
frame ::= ROW_HEAD {COL} COL_LAST
```

`COL_LAST`는 별도 종료 부호만 보내는 것이 아니라 마지막 열 번호도 함께 운반한다. 따라서 한 행에 `k≥1`개의 이벤트가 있으면 `ROW_HEAD` 1개와 열 단어 `k`개, 총 `k+1`개의 6-bit word가 필요하다. 송신기는 `REPEAT`를 생성하지 않으며, 해당 tag는 확장 가능성을 위해 예약만 했다.

### 5.3 예시: 한 행의 네 이벤트

행 5의 열 1, 4, 9, 14가 pending이라고 하자. V1-row는 다음 네 word를 보낸다.

```text
{5,1}, {5,4}, {5,9}, {5,14}        // 4 × 8 = 32 payload bits
```

V2는 다음 다섯 word를 보낸다.

```text
ROW_HEAD(5), COL(1), COL(4), COL(9), COL_LAST(14)
                                             // 5 × 6 = 30 payload bits
```

두 표현이 복원하는 이벤트 집합은 같고, 이 경우 V2가 2 bit 적다. `k=1`이면 V2가 header 때문에 12 bit/event가 되어 flat의 8 bit/event보다 크다. 따라서 burst가 충분히 길다는 전제가 중요하다.

### 5.4 ready/valid 및 stall 규칙

모든 송신 경계는 전송이 `valid && ready`인 클록 에지에서 성립한다. `valid=1, ready=0`이면 송신기는 tag와 data를 유지하고, mask 포인터를 전진시키거나 ack를 중복 발생시키지 않는다. Testbench는 stall 직전 payload를 저장해 stall 동안 bit 단위 안정성을 확인한다. `ready`가 다시 1이 되면 같은 word가 정확히 한 번 소비된다.

### 5.5 ack와 snapshot의 관계

행 배처는 요청 map을 관찰해 선택 행과 mask를 snapshot하고, batch가 downstream에 수락되는 시점에 그 mask와 동일한 multi-hot `req_ack`를 발생시킨다. 아직 선택되지 않은 행 또는 snapshot 뒤에 새로 들어온 사건에는 ack하지 않는다. source는 자신의 ack가 샘플될 때까지 req를 유지해야 한다. 이 계약은 입력 사건의 소유권이 source에서 batcher로 넘어가는 경계를 명확히 한다.

### 5.6 reset과 오류 복구

동기식 active-high reset이 들어오면 송신기의 pending output, 진행 중인 batch 및 수신기의 partial frame은 폐기된다. reset 직후 source가 전달해야 할 이벤트는 새 요청으로 다시 제시해야 한다. 수신기는 row context 없이 들어온 `COL`/`COL_LAST`, 범위 밖 row/col, 예약 `REPEAT` 등의 malformed sequence를 error로 세고 정의된 idle 상태로 복귀한다. 이는 오류를 조용히 정상 이벤트로 오인하지 않게 하지만, 링크 수준 재전송이나 오류 정정은 제공하지 않는다.

---

## 6. 검증 전략과 결과

### 6.1 이중 시뮬레이터 회귀

동일 RTL을 서로 다른 두 시뮬레이터에서 실행하여 특정 simulator의 문법 허용 또는 스케줄링 특성에만 의존하지 않는지 확인했다.

- 로컬: AMD Vivado 2026.1 XSim
- 서버: Cadence Xcelium 23.09-s013
- testbench 기준 clock period: 10 ns
- 최종 회귀군: 5개

최종 실행의 통과 표식은 다음과 같다.

```text
AER_FINAL_XSIM_PASS cases=5
AER_FINAL_XRUN_PASS cases=5
```

이는 다섯 시험군이 두 simulator에서 모두 종료 조건과 scoreboard 검사를 통과했음을 뜻한다. 합성 후 gate-level timing simulation을 의미하지는 않는다.

XSim에서는 Flat compare 1건, FIFO depth 1/3/4 3건, standalone codec 1건, malformed RX 1건, 통합 비교 1건으로 총 7회의 독립 실행을 수행했다. 각 실행의 종료 시간 합은 77,950 ns이며 10 ns clock 기준 7,795 cycle에 해당한다. 이는 서로 다른 directed 실행의 경과 시간을 합한 값이지 하나의 장기 무작위 workload, coverage 수치 또는 완전 탐색을 뜻하지 않는다.

### 6.2 회귀군 구성

| 회귀군 | 핵심 대상 | 주요 검사 | 결과 |
|---|---|---|---|
| Flat compare | V0, V1-flat-F0 | 256주소, fixed/RR 공정성, wrap, stall, reset | XSim/Xcelium PASS |
| V1 FIFO | V1-flat + FIFO | depth 1/3/4, full pop+push, 보유 용량, reset/stall | XSim d1/d3/d4, Xcelium d4 PASS |
| Standalone codec | V2 TX/RX | k sweep, sparse mask, stall, event 복원 | XSim/Xcelium PASS |
| Malformed RX | V2 RX | 잘못된 tag/범위, error count, resync | XSim/Xcelium PASS |
| Integrated V1-row/V2 | 공통 batcher + 각 TX | 같은 이벤트 집합, payload, row RR, reset | XSim/Xcelium PASS |

### 6.3 Flat compare 세부 결과

single-event sweep에서는 각 DUT가 256개 주소를 각각 한 번씩 전달하여 총 512개 관측 이벤트를 만들었다. V1 라운드로빈은 두 차례의 전체 순환에서 512 accepts를 완료했다. sparse request와 포인터 wrap, downstream stall 중 출력 안정성, 한 word 소비와 다음 word 보유가 같은 주기에 일어나는 consume/replace, reset/stall 조합도 검사했다.

공정성 지향 시험은 두 주소가 포화 요청을 유지하는 조건이다. V0 fixed priority는 낮은 주소 512회, 피해 주소 0회였고 V1 round-robin은 256회, 256회였다. 이 결과는 제7장에서 별도로 해석한다.

### 6.4 V1-flat FIFO 세부 결과

명시적 FIFO 깊이 1, 3, 4를 각각 RTL simulation으로 확인했다. core 출력 보유 단계를 포함한 총 내부 보유 가능량은 각각 2, 4, 5 events이다. 각 깊이에서 256개 single address, 두 포화 요청원의 `256/256` 라운드로빈 서비스, reset/stall 복구를 확인했다. 최종 서버 회귀 및 Genus 표의 대표 구성은 depth 4이다. 이 시험 결과를 V1-row 또는 V2의 FIFO 증명으로 확대하지 않으며, depth 8/16을 검증했다고도 주장하지 않는다.

### 6.5 V2 standalone codec 및 malformed 입력

Standalone codec 시험은 39개 이벤트가 45개 TX word로 부호화되고 다시 같은 이벤트로 복원되는 것을 확인했다. 이 과정에서 15회 stall을 주었고, 별도 오류 자극 3건 뒤에도 정상 복구를 확인했다. `k=1,2,3,4,8,16` burst와 sparse column mask를 모두 포함한다.

Malformed RX 시험은 기본 16×16에서는 4-bit 필드의 모든 값이 유효해 범위 밖 코드를 만들 수 없다는 점을 고려해 `N_ROWS=10`, `N_COLS=12`로 구성하였다. row context 없는 `COL` 및 `COL_LAST`, idle/active 상태의 `REPEAT`, invalid row, invalid `COL`, invalid `COL_LAST`, 오류 뒤 정상 프레임 복구를 자극했다. 예상 protocol error 9개를 정확히 세고, 복구 뒤 유효 이벤트 8개를 출력했으며, 4회 stall에서도 출력 안정성을 만족했다.

### 6.6 통합 V1-row/V2 결과

공통 행 배처를 포함한 통합 시험은 각 `k`별 payload 결과, 총 34 events의 aggregate 결과, sparse mask, reset recovery를 확인했다. 여러 행이 계속 요청하는 지향 시험에서 관측된 행 서비스 순서는 다음과 같다.

```text
0, 4, 8, 15, 0, 4, 8, 15
```

이는 선택된 네 행 사이에서 row-level round-robin 포인터가 wrap하는 것을 보인다. 통합 자극 중 서로 다른 구간에서 23회, 27회, 10회의 downstream stall을 삽입했으며, 두 transmitter 모두 stall 동안 word를 안정적으로 유지했다.

### 6.7 Scoreboard의 실패 조건

각 scoreboard는 기대 이벤트의 집합과 순서를 해당 시험의 계약에 맞게 추적한다. 다음 중 하나라도 발생하면 PASS 표식을 출력하지 않는다.

- 요청하지 않은 좌표가 출력되는 ghost event
- 같은 입력 사건의 duplicate output
- 기대 이벤트 누락 또는 timeout
- row/column 불일치
- stall 동안 payload 또는 valid 변경
- 허용되지 않은 tag 순서 또는 범위
- reset 뒤 stale output 재등장
- 예상 error count와 실제 count 불일치

따라서 PASS는 파형을 눈으로 확인한 결과가 아니라 자동 판정의 결과이다. 다만 formal proof나 모든 가능한 입력 순열의 완전 탐색은 아니며, 제시한 directed 회귀 범위 안의 증거이다. 본 단계의 자극은 모두 directed이며, 무작위 자극·SVA·coverage 수집은 포함하지 않았다.

---

## 7. 중재 공정성과 기아 제거

![그림 2. 포화된 두 요청원에서 fixed priority와 round-robin의 서비스 횟수](assets/fairness_service.png)

**그림 2.** 동일하게 포화된 두 요청원에 대해 V0는 `512/0`, V1 round-robin은 `256/256`을 기록했다.

### 7.1 지향성 포화 시나리오

기아 여부를 분명히 드러내기 위해 두 요청원이 매 service 기회에 계속 request를 유지하도록 했다. fixed priority V0는 매번 더 높은 우선순위의 낮은 주소를 선택한다. 512회의 관측 창 안에서 피해 주소는 한 번도 선택되지 않았다. 이는 유한 시험에서 “영원히”를 증명한 것은 아니지만, 요청이 동일하게 유지되는 한 선택 규칙상 결과가 바뀌지 않는 구조적 기아 사례이다.

V1 round-robin은 한 주소를 서비스한 다음 탐색 시작점을 그 다음 주소로 이동한다. 같은 조건에서 각 요청원이 256회씩 선택되었다. 포인터 wrap과 stall을 함께 시험했기 때문에 단순한 무부하 교대만 확인한 것은 아니다.

### 7.2 Jain 공정성 지수

두 요청원의 서비스 횟수를 `x₁`, `x₂`라 할 때 Jain 지수는 다음과 같다.

```text
J(x) = (x₁ + x₂)² / (2(x₁² + x₂²))
```

- V0 fixed priority: `x=[512,0]`, `J=0.5`
- V1 round-robin: `x=[256,256]`, `J=1.0`

두 요청원에서 0.5는 한 요청원만 서비스를 독점한 경우이고, 1.0은 완전 균등한 경우이다. 따라서 이 directed condition에서는 round-robin이 기아를 제거하고 균등 서비스를 제공했다.

### 7.3 공정성 결과의 한계

이 수치는 임의의 실제 센서 트래픽에 대한 장기 평균이 아니다. 두 source가 동일하게 포화된 의도적 worst-case 자극의 결과다. 요청률이 서로 다르거나 일부 행의 burst 직렬화 시간이 길면, event-level 지연 분포는 서비스 횟수만으로 설명되지 않는다. 특히 V1-row/V2는 한 번 선택한 행의 mask 전체를 직렬화한 뒤 다음 행을 선택하므로 row-level fairness와 event-level latency가 같지 않다. 향후에는 요청률별 평균/99-percentile 지연, 최대 대기 cycle, 버스트 길이 가중 공정성을 함께 측정해야 한다.

---

## 8. 버스트 길이 k에 따른 payload 효율

### 8.1 해석식

V1-row는 이벤트마다 8-bit 전체 좌표를 보내므로 같은 행에 `k`개 이벤트가 있을 때 payload는 다음과 같다.

```text
B_flat(k) = 8k bits
b_flat(k) = 8 bits/event
```

V2는 6-bit `ROW_HEAD` 하나와 6-bit 열 word `k`개를 보낸다.

```text
B_V2(k) = 6(k+1) bits
b_V2(k) = 6(k+1)/k = 6 + 6/k bits/event
```

두 방식의 손익분기는 `6(k+1)=8k`, 즉 `k=3`이다. 정수 burst에서 V2가 엄격히 작은 조건은 `k≥4`이다. `k`가 커질수록 header가 분산되어 6 bit/event에 가까워진다. 16열 배열에서 최대 `k=16`이므로 현재 구조의 최저값은 6.375 bit/event이다.

### 8.2 k별 측정 결과

![그림 3. 동일 행 이벤트 수 k에 따른 payload bits/event](assets/payload_bits_per_event.png)

**그림 3.** V1-row는 8 bit/event로 일정하고, V2는 `6+6/k`를 따른다. `k=3`이 손익분기다.

| 같은 행의 이벤트 수 `k` | V1-row word 수 | V1-row bits/event | V2 word 수 | V2 bits/event | V2 판단 |
|---:|---:|---:|---:|---:|---|
| 1 | 1 | 8 | 2 | 12 | 4 bit/event 증가 |
| 2 | 2 | 8 | 3 | 9 | 1 bit/event 증가 |
| 3 | 3 | 8 | 4 | 8 | 손익분기 |
| 4 | 4 | 8 | 5 | 7.5 | 0.5 bit/event 감소 |
| 8 | 8 | 8 | 9 | 6.75 | 1.25 bit/event 감소 |
| 16 | 16 | 8 | 17 | 6.375 | 1.625 bit/event 감소 |

표의 V2 값 `12, 9, 8, 7.5, 6.75, 6.375 bit/event`는 RTL 통합 회귀의 word count와 식이 일치했다. 이 일치는 프로토콜 구현이 의도한 framing rule을 따르는지 확인하는 동시에, 단순 이론식만 제시하는 오류를 줄인다.

### 8.3 34-event aggregate 사례

`k=1,2,3,4,8,16`의 여섯 batch를 모두 합치면 총 이벤트 수는 34개다.

```text
V1-row: 34 words × 8 bits = 272 bits
V2:     (34 column words + 6 row heads) × 6 bits = 240 bits
reduction = (272 - 240) / 272 = 11.7647% ≈ 11.765%
```

이 aggregate는 선택한 여섯 burst 크기에 대한 회귀 벡터 결과이며 실제 workload 분포의 평균을 뜻하지 않는다. 예를 들어 모든 batch가 `k=1`이면 V2는 더 나쁘고, 큰 공간 burst가 많을수록 이득이 커진다. 그러므로 최종 시스템 적용 전에는 목표 센서 데이터에서 동일 행 집적도 분포를 측정해야 한다.

### 8.4 payload-only 지표의 범위

본 계산은 유효 payload word의 bit 수만 비교한다. V2의 word 폭이 8 bit에서 6 bit로 줄었다고 해서 총 핀 수, PHY symbol, cycle 수, 소비 에너지가 같은 비율로 줄었다고 볼 수 없다. 현재 직렬화기는 batch당 header cycle 하나를 추가하므로 word 수 기준으로는 항상 `k+1` 대 `k`이다. 실제 링크가 6-bit 폭으로 구현되는지, 8-bit container 안에 6 bit를 실어 보내는지, line coding을 쓰는지에 따라 물리적 이득이 달라진다. 따라서 이 절의 결론은 **논리 payload 표현량**에 한정한다.

### 8.5 배치 간 idle을 포함한 처리량과 data/tag wire-cycle

다음 batch가 대기하고 downstream이 계속 ready인 정상상태에서, 현재 batch의 마지막 출력 word가 수락된 뒤 다음 batch의 첫 출력 word가 나타나기 전까지 `out_valid=0`인 cycle이 두 번 발생한다. 행 배처는 기존 batch가 수락된 edge에서 `batch_valid`를 내리지만 같은 edge에 다음 batch를 적재하지 않으며, V1-row와 V2 직렬화기는 idle 상태에서만 새 batch를 수락한다. 이는 §3.4의 no-prefetch 선택이 현재 구현의 cycle 동작에 미치는 직접적인 결과다.

stall이 없고 같은 크기 `k`의 batch가 연속된다고 가정하면 다음과 같다.

| 구조 | batch initiation interval | event 처리량 | 100 MHz, `k=4` | native-width wire-cycle/event |
|---|---:|---:|---:|---:|
| V1-row-F0 | `k+2` cycle | `k/(k+2)` event/cycle | 66.7 Mevent/s | `8+16/k` |
| V2-F0 | `k+3` cycle | `k/(k+3)` event/cycle | 57.1 Mevent/s | `6+18/k` |

`8+16/k`와 `6+18/k`는 각 cycle을 구조의 native data/tag word 폭인 8 bit와 6 bit로 가중한 capacity proxy다. 두 식은 `k=1`에서 24 wire-cycle/event로 같고, 정수 `k≥2`에서는 V2가 더 작다. 이 교점은 V1-row를 8-bit, V2를 6-bit 링크로 각각 구현하는 조건에만 성립한다. 공통 8-bit container를 사용하면 V1-row는 `8+16/k`, V2는 `8+24/k wire-cycle/event`가 되어 모든 유한 `k`에서 V2가 더 크다. 이 값은 `valid/ready`, clock/reset, PHY, line coding과 에너지를 제외하므로 실제 pin traffic이나 소비 에너지로 해석하지 않는다.

cycle 처리량은 별개다. 모든 유한 `k`에서 `k/(k+3) < k/(k+2)`이므로 동일 주파수의 V2는 V1-row보다 느리다. 따라서 현재 V2가 보인 이득은 `k≥4`에서의 **논리 payload 감소**와, V2를 별도 6-bit 링크로 구현한다고 가정했을 때 `k≥2`에서의 **data/tag wire-cycle 감소**이다. 반면 모든 유한 `k`에서 cycle 처리량은 V1-row보다 낮으므로 **events/s 향상은 입증되지 않았다**. 두 idle cycle을 없애려면 batch 수락과 다음 snapshot을 겹치는 fall-through 또는 prefetch 경로와 함께 `req_ack` 소유권 및 중복 전송 방지를 다시 검증해야 하므로 2차 설계 항목으로 남긴다.

---

## 9. Genus 합성 및 PPA 결과

### 9.1 합성 조건

다섯 송신 top을 같은 Cadence Genus 흐름으로 합성하였다.

| 항목 | 조건 |
|---|---|
| 합성 도구 | Cadence Genus 23.14-s090_1 |
| 표준셀 라이브러리 | 제공 45 nm `slow_vdd1v0_basicCells.lib` |
| 보고 operating condition | `PVT_0P9V_125C (balanced_tree)` |
| 기준 clock | 10.0 ns, 100 MHz |
| clock uncertainty | 0.1 ns |
| input/output delay | 1.0 ns |
| 입력 구동 조건 | `set_driving_cell`/`set_input_transition` 미설정; 외부 입력 slew 미모델링 |
| 출력 부하 조건 | `set_load` 미설정; 명시적 외부 용량 부하 미모델링 |
| 합성 단계 | `syn_generic → syn_map → syn_opt` |
| 물리 단계 | pre-layout; placement/routing/CTS 미수행 |
| 전력 | vectorless; VCD/SAIF activity annotation 없음 |
| PPA 경계 | transmitter-only; RX, pad, PHY, clock tree 제외 |

제공 demo Liberty의 timing lookup table은 2×2이며, 실제 sign-off용 7×7 characterization과 같은 정확도를 전제할 수 없다. 1.0 ns의 input/output delay는 외부 timing budget이며 입력 slew나 출력 용량 부하를 모델링한 값은 아니다. 또한 최상위 critical path가 모두 `req` 입력에서 시작하지만 입력 구동 cell과 출력 부하를 지정하지 않았으므로 I/O 경계의 timing과 전력은 실제 pad·배선 조건보다 낙관적일 수 있다. 따라서 아래 수치와 §9.7의 sweep은 동일한 이상화 조건에서의 구조 간 상대 비교를 위한 1차 자료다. 절대 면적, 절대 전력, 실리콘 최대주파수 보증값이 아니다.

### 9.2 100 MHz 결과

![그림 4. 100 MHz Genus pre-layout 면적 및 vectorless 전력 비교](assets/genus_ppa_100mhz.png)

**그림 4.** 동일 demo Liberty와 제약에서 얻은 상대 비교다. 전력은 vectorless이고 수신기·pad·배치배선은 제외된다.

| Top | Cells | Area (µm²) | Setup WNS (ns) | Total power (µW) | 명시적 FIFO |
|---|---:|---:|---:|---:|---|
| V0 | 800 | 1095.084 | +5.0309 | 7.63186 | F0 |
| V1-flat | 1709 | 2512.674 | +3.9022 | 31.8016 | F0 |
| V1-flat FIFO | 1819 | 2899.476 | +3.9022 | 44.137 | depth 4 |
| V1-row | 851 | 1438.794 | +5.6674 | 19.9171 | F0 |
| V2 | 894 | 1483.938 | +5.6824 | 20.1652 | F0 |

모든 top은 100 MHz setup에서 non-negative WNS를 보였고 TNS는 0이었다. WNS가 양수라는 사실은 해당 제약을 만족했다는 뜻이며, 이 한 점만으로 최대 동작주파수를 확정할 수는 없다.

### 9.3 중재 정책 비용: V0→V1-flat-F0

평면 주소와 buffering 경계를 유지하고 fixed priority를 256-way round-robin으로 바꾸면 다음 변화가 나타났다.

- Cells: 800→1709, **+113.625%**
- Area: 1095.084→2512.674 µm², **+129.450%**
- Vectorless power: 7.63186→31.8016 µW, **+316.695%**
- Setup WNS: +5.0309→+3.9022 ns

즉 directed worst-case에서 기아를 제거하는 대신 포인터와 wrap 탐색 논리가 추가되었다. 전력 증가율은 activity가 주어지지 않은 vectorless 결과이므로 실제 workload 전력 배수로 단정하지 않는다. 이 비교는 공정성을 “무료”로 얻었다는 주장이 아니라, 명시적 구현 비용과 함께 얻었다는 결과다.

### 9.4 큐 비용: V1-flat-F0→V1-flat-FIFO-D4

같은 라운드로빈 core와 8-bit flat protocol에 depth-4 FIFO를 추가한 변화는 다음과 같다.

- Cells: 1709→1819, **+6.437%**
- Area: 2512.674→2899.476 µm², **+15.394%**
- Vectorless power: 31.8016→44.137 µW, **+38.789%**
- Setup WNS: +3.9022→+3.9022 ns

FIFO는 core 보유 단계와 합쳐 다섯 이벤트의 backpressure 흡수 공간을 제공하지만, 평균 또는 최대 end-to-end latency 개선을 본 합성표만으로 주장할 수 없다. queue는 burst 흡수와 source decoupling을 제공하는 대신 면적과 전력을 사용한다.

### 9.5 구조 맥락: V1-flat-F0→V1-row-F0

V1-row는 V1-flat 대비 cells -50.205%, area -42.739%, vectorless power -37.371%로 합성되었다. 그러나 앞서 설명했듯 이 비교에는 256-way event 선택에서 row snapshot/column serializer로의 구조 변화가 포함된다. 따라서 이 감소를 V2 framing의 이득으로 포함하지 않는다. 다만 16×16 event map을 직접 평면 중재하는 구조가 본 library/제약에서 큰 조합 비용을 가졌다는 설계 관찰로 활용할 수 있다.

### 9.6 공정 protocol 비용: V1-row-F0→V2-F0

공통 행 배처 이후의 출력 표현만 바꾼 핵심 비교는 다음과 같다.

- Cells: 851→894, **+5.053%**
- Area: 1438.794→1483.938 µm², **+3.138%**
- Vectorless power: 19.9171→20.1652 µW, **+1.246%**
- Setup WNS: +5.6674→+5.6824 ns, 여유 변화 **+0.0150 ns**

즉 V2 송신기는 이 공통 경계에서 약 3.138%의 면적 증분으로 aggregate 회귀 payload를 11.765% 줄였다. 두 백분율의 분모와 의미가 다르므로 “면적 3.138%를 써서 시스템 전체 에너지를 11.765% 줄였다”라고 해석하지 않는다. 전자는 pre-layout cell area, 후자는 선택된 사건 집합의 논리 payload bit 수다.

수신기 포함 규모를 가늠하기 위한 별도 참고치로 `aer_frame_rx`를 같은 10 ns·demo Liberty 조건에서 단독 합성한 결과는 209 cells, 519.840 µm², vectorless 13.6782 µW, setup WNS `+6.1536 ns`였다. 이를 V2 송신기와 단순 산술 합산하면 1103 cells, 2003.778 µm², 33.8434 µW이며, V1-row-F0 송신기 대비 각각 약 `+29.61%`, `+39.27%`, `+69.92%`다. V1-row 측의 대응 수신기 합성치가 없으므로 이 백분율은 TX/RX가 대칭인 end-to-end 비교가 아니라, TX-only V1-row를 분모로 V2 RX 규모를 더한 비대칭 참고치다. 또한 TX와 RX를 한 hierarchy에서 최적화한 통합 합성 결과가 아니므로 receiver 포함 시스템 PPA 비교 결론으로 사용하지 않는다.

### 9.7 Fmax sweep

100 MHz 한 점의 WNS를 이용해 `1/(10 ns-WNS)`처럼 Fmax를 역산하면 재합성 시 최적화 변화와 제약 효과를 반영하지 못한다. 따라서 별도 clock-period sweep 결과만 사용한다.

동일 library, I/O delay, uncertainty, synthesis effort 및 transmitter-only 경계를 유지하고 V1-row-F0와 V2-F0를 각 주기에서 다시 합성하였다.

| Clock period | Frequency | V1-row WNS | V2 WNS | TNS / violating paths | 판정 |
|---:|---:|---:|---:|---:|---|
| 5.0 ns | 200.0 MHz | +1.2180 ns | +1.2180 ns | 0 / 0 | PASS |
| 4.0 ns | 250.0 MHz | +0.2792 ns | +0.2792 ns | 0 / 0 | PASS |
| 3.5 ns | 285.7 MHz | +0.0098 ns | +0.0098 ns | 0 / 0 | PASS |
| 3.4 ns | 294.1 MHz | +0.0059 ns | +0.0059 ns | 0 / 0 | PASS |
| 3.0 ns | 333.3 MHz | +0.0000 ns | +0.0004 ns | 0 / 0 | PASS |

따라서 **333.3 MHz는 이번 sweep에서 검증된 최고 통과 동작주파수**다. 더 짧은 주기의 실패점을 찾지 않았으므로 이를 bounded Fmax 또는 실리콘 최대주파수라고 부르지 않는다. 특히 V1-row의 표시 WNS가 0.0000 ns이므로 333.3 MHz를 실사용 여유가 있는 목표값으로 권고하는 것도 아니다. 제출 결과의 보수적 기준 동작점은 100 MHz이고, sweep은 합성 구조의 추가 주파수 여력을 보이는 참고 자료다.

---

## 10. 재현 방법과 증거 추적성

### 10.1 재현 원칙

결과를 재현하려면 RTL만이 아니라 top, parameter, simulator version, compile file set, clock/reset semantics, 합성 library 및 제약을 함께 고정해야 한다. 본 과제는 최종 회귀 스크립트와 Genus 스크립트를 저장하고, PASS marker와 원본 report를 수치의 근거로 남긴다. 보고서 표의 숫자는 수기로 새로 추정하지 않고 해당 산출물과 대조한다.

### 10.2 기능 회귀

프로젝트 루트에서 각 환경에 맞는 최종 스크립트를 실행한다.

- [XSim 최종 회귀 스크립트](../scripts/run_final_regression_xsim.ps1)
- [Xcelium 최종 회귀 스크립트](../scripts/run_final_regression_xrun.csh)

실행이 성공하면 각각 `AER_FINAL_XSIM_PASS cases=5`, `AER_FINAL_XRUN_PASS cases=5`가 출력되어야 한다. 개별 test의 PASS만 보고 전체 회귀 성공으로 판단하지 않고, 스크립트의 최종 case count까지 확인한다.

### 10.3 합성

Genus 조건과 대상 top은 [합성 스크립트](../scripts/genus_synth_system.tcl)에 기록되어 있다. 기본 V1-flat FIFO parameter는 depth 4다. 각 top별 `area.rpt`, `timing.rpt`, `qor.rpt`, `power_vectorless.rpt`, `check_design.rpt`, mapped netlist 및 SDC를 함께 보존한다. 보고서의 V0 및 V1-flat 원본 예시는 다음 경로에서 추적할 수 있다.

- [V0 Genus 보고서 디렉터리](../reports/snu/genus/aer_v0_top/)
- [V1-flat Genus 보고서 디렉터리](../reports/snu/genus/aer_v1_top/)

동일한 이름의 top이라도 RTL 변경 뒤 생성한 report를 섞지 않도록 실행 시각, commit 또는 보관 bundle을 함께 고정하는 것이 바람직하다. 본 보고서의 표는 10.0 ns 제약의 최종 100 MHz 묶음을 기준으로 한다.

### 10.4 RTL 추적 경로

- [V0 top](../rtl/aer_v0_top.v)
- [V1-flat top](../rtl/aer_v1_top.v)
- [V1-row top](../rtl/aer_v1_row_top.v)
- [V2 top](../rtl/aer_v2_top.v)
- [공통 row batcher](../rtl/aer_row_batcher.v)
- [V2 frame receiver](../rtl/aer_frame_rx.v)

이 경로들은 심사 문서에서 구현 근거를 빠르게 확인하기 위한 것이다. 최종 제출 bundle을 만들 때에는 링크가 가리키는 상대경로와 포함 파일 목록이 유지되는지 다시 검사해야 한다.

---

## 11. 한계와 후속 과제

### 11.1 비동기 AER과의 차이

본 설계는 동기식 single-clock RTL이다. 따라서 비동기 중재기의 metastability 처리, request/acknowledge 왕복 지연, delay-insensitive code, bundled-data timing, CDC, 비동기 링크의 idle power는 평가하지 않았다. “AER의 공유 주소 사건”이라는 기능 개념을 사용하지만, 전통적 asynchronous AER 회로의 회로 수준 대체물이라고 주장하지 않는다.

### 11.2 이벤트 보존 범위

sticky request bit는 source당 pending event 하나를 표현한다. ack 전에 같은 source에서 여러 이벤트가 발생하면 개수를 보존하지 못할 수 있다. V1-flat FIFO가 downstream backpressure를 흡수하더라도 source 앞단의 중복 사건 계수 문제를 해결하지 않는다. 향후 source-side counter/FIFO, overflow flag, loss accounting을 추가하고 최대 입력률 조건에서 무손실 범위를 정량화해야 한다.

### 11.3 latency와 throughput

현재 보고서는 정확성, 공정성 서비스 횟수, payload, 합성 PPA를 중심으로 한다. §8.5의 무stall 연속 batch 계산에서 V2의 cycle 처리량은 모든 유한 `k`에서 V1-row보다 낮다. 링크 word 폭의 물리적 매핑은 data/tag wire-cycle에 영향을 주지만 cycle 처리량 자체를 바꾸지는 않는다. 표의 100 MHz 값은 정상상태 계산치이며 실제 workload의 events/s와 latency를 측정한 결과는 아니다. 또한 batcher가 serializer busy 동안 prefetch하지 않아 burst가 모이는 대신 행 대기 시간이 늘 수 있다. 향후 측정 항목은 events/s, words/s, 평균 및 tail latency, batch 형성 대기, FIFO occupancy, overflow이다.

### 11.4 workload 의존성

34-event aggregate의 11.765% payload 감소는 `k=1,2,3,4,8,16`을 한 번씩 포함한 시험 벡터 결과다. 실제 이득은 같은 행에 이벤트가 얼마나 모이는지에 의해 결정된다. 목표 센서 또는 뉴런 모델에서 `P(k)`를 얻고 다음 기댓값을 계산해야 한다.

```text
E[b_V2] = Σ_k P_event-weighted(k) · (6 + 6/k)
```

batch 단위 분포와 event 가중 분포를 혼동하지 않아야 한다. 공간 집적도가 낮으면 adaptive하게 flat과 framed mode를 선택하는 hybrid protocol도 후속 후보이다.

### 11.5 프로토콜 완전성

`REPEAT` tag는 예약되어 있지만 송신하지 않고 수신기가 오류로 처리한다. sequence number, CRC, timeout, retransmission, link reset marker도 없다. malformed recovery 시험은 decoder의 방어적 동작을 확인하지만 bit error 환경의 신뢰성을 보장하지 않는다. 실사용 링크에서는 명시적 resynchronization marker와 error-detection 정책이 필요하다.

### 11.6 합성 수치의 한계

현재 주 PPA 비교는 pre-layout, transmitter-only, demo Liberty 결과다. power는 VCD/SAIF가 없는 vectorless 추정이고 실제 event rate나 glitch activity를 반영하지 않는다. clock tree, routing capacitance, pad 및 receiver가 제외되어 있다. §9.6의 RX 단독값은 이 주 비교와 분리된 비대칭 규모 참고치다. demo Liberty의 2×2 timing table과 보고 operating condition도 sign-off 품질의 절대값 해석에 부적합하다. 후속 단계에서는 정상/희소/포화 workload별 SAIF 기반 전력, 배치·배선 후 STA, extracted parasitic, receiver 포함 system boundary를 제시해야 한다.

### 11.7 검증 범위의 한계

XSim/Xcelium 이중 회귀는 구현 신뢰도를 높이지만 exhaustive proof가 아니다. 특히 req/ack 동시 변화, reset과 full FIFO의 모든 조합, parameter 전 범위, 장시간 random backpressure는 formal property 또는 더 넓은 constrained-random 검증이 필요하다. V1-row와 V2는 F0만 검증되었으며, FIFO를 결합한 구성은 별도 top과 scoreboard로 다시 증명해야 한다. V1-flat FIFO도 기능 증명 범위는 depth 1/3/4다.

---

## 12. 결론

본 과제는 16×16 사건 발생원의 공유 채널에서 나타나는 두 문제를 분리해 설계하고 검증하였다. V0와 V1-flat의 동일 평면 주소 경계에서 fixed priority를 round-robin으로 교체함으로써, 포화 두-source 시험의 서비스 결과를 `512/0`에서 `256/256`으로 바꾸고 directed starvation을 제거했다. 이때 합성 비용도 함께 제시하여 공정성의 이점과 구현 대가를 동시에 기록하였다.

V2의 공간 버스트 효율은 V1-flat이 아니라 동일한 row batcher를 공유하는 V1-row를 기준으로 평가했다. 6-bit tagged frame은 동일 행 이벤트 `k`개에 대해 `6+6/k bit/event`를 사용하며, `k=3`에서 8-bit flat 주소와 같고 `k≥4`에서 더 작다. RTL 회귀에서 `k=1,2,3,4,8,16`의 결과는 각각 `12, 9, 8, 7.5, 6.75, 6.375 bit/event`로 식과 일치했다. 총 34 events에서는 272 bit에서 240 bit로 11.765% payload 감소를 확인했다.

기능적으로는 XSim과 Xcelium에서 다섯 회귀군이 모두 통과했다. 별도의 V1-flat FIFO는 depth 1/3/4만 증명했으며, V1-row와 V2 결과는 FIFO F0임을 명시하였다. 100 MHz Genus 결과에서 공통 배처 기준 V2의 증분은 V1-row 대비 셀 +5.053%, 면적 +3.138%, vectorless 전력 +1.246%였고 두 top 모두 setup을 만족했다. 재합성 주기 sweep에서는 333.3 MHz까지 TNS 0, violating path 0을 확인했지만 실패점을 찾지 않았으므로 bounded Fmax로 주장하지 않는다.

따라서 1차 단계의 결론은 다음과 같다. **라운드로빈은 재현 가능한 worst-case에서 고정 우선순위 기아를 제거하며, 행 헤더 기반 V2는 충분한 공간 버스트에서 작은 RTL 증분으로 논리 payload를 줄인다.** 다만 이 주장은 동기식 재해석, payload-only 통신량, vectorless·pre-layout·demo Liberty·transmitter-only 주 PPA 비교 경계 안에서만 유효하다. 다음 단계는 실제 workload의 `k` 분포, SAIF 기반 전력, latency/throughput, 배치·배선 후 timing, source-side event 보존 및 실패점을 포함한 더 촘촘한 Fmax 탐색으로 시스템 수준의 유효성을 판단하는 것이다.

---

## 참고문헌

[1] K. A. Boahen, “Point-to-Point Connectivity Between Neuromorphic Chips Using Address Events,” *IEEE Transactions on Circuits and Systems II: Analog and Digital Signal Processing*, vol. 47, no. 5, 2000.

[2] E. Culurciello and A. G. Andreou, “A Comparative Study of Access Topologies for Chip-Level Address-Event Communication Channels,” *IEEE Transactions on Neural Networks*, vol. 14, no. 5, 2003.

[3] K. A. Boahen, “A Burst-Mode Word-Serial Address-Event Link—I: Transmitter Design,” *IEEE Transactions on Circuits and Systems I: Regular Papers*, vol. 51, no. 7, pp. 1269–1280, 2004.

[4] K. A. Boahen, “A Burst-Mode Word-Serial Address-Event Link—II: Receiver Design,” *IEEE Transactions on Circuits and Systems I: Regular Papers*, vol. 51, no. 7, 2004.

[5] K. A. Boahen, “A Burst-Mode Word-Serial Address-Event Link—III: Analysis and Test Results,” *IEEE Transactions on Circuits and Systems I: Regular Papers*, vol. 51, no. 7, 2004.

[6] N. Imam and R. Manohar, “Address-Event Communication Using Token-Ring Mutual Exclusion,” *17th IEEE International Symposium on Asynchronous Circuits and Systems (ASYNC)*, pp. 99–108, 2011.

[7] P. Purohit and R. Manohar, “Hierarchical Token Rings for Address-Event Encoding,” 2021.

[8] P. Lichtsteiner, C. Posch, and T. Delbruck, “A 128×128 120 dB 15 μs Latency Asynchronous Temporal Contrast Vision Sensor,” *IEEE Journal of Solid-State Circuits*, vol. 43, no. 2, 2008.

[9] G. Gallego et al., “Event-Based Vision: A Survey,” *IEEE Transactions on Pattern Analysis and Machine Intelligence*, 2020.

### 내부 재현 자료

[10] NEXUS AER RTL source set: V0/V1/V2 tops, common row batcher, flat/frame transmitters, receiver, FIFO.

[11] NEXUS AER final XSim/Xcelium regression scripts and testbenches, final markers `AER_FINAL_XSIM_PASS cases=5`, `AER_FINAL_XRUN_PASS cases=5`.

[12] NEXUS AER Cadence Genus 23.14-s090_1 synthesis scripts and 100 MHz reports: area, timing, QoR, vectorless power, design checks, mapped netlists and SDC.
