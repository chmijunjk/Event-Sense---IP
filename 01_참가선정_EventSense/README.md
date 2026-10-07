# 참가선정 단계 — EventSense-IP (완료)

제27회 반도체설계대전 참가팀 선정을 위해 만든 프로젝트다. **이 단계는 끝났다.**
1차 자료는 상위 폴더의 `02_1차과제_AER`, 현재 2차 초안과 검토 자료는
`03_2차과제_WorldMapper`에 있다.

| 폴더 | 내용 |
| --- | --- |
| [EventSense-IP](EventSense-IP/) | RTL, 시뮬레이션, FPGA 빌드 스크립트, 보고서 전체 |
| [eventsense-rtl-site](eventsense-rtl-site/) | 프로젝트 소개 웹사이트 소스. GitHub에는 일반 폴더로 포함하며 설치된 node_modules는 제외 |

## 주요 문서

1. [제출 체크리스트](EventSense-IP/report/대회제출/제출_체크리스트.md)
2. [설계결과물 설명서](EventSense-IP/report/대회제출/설계결과물_설명서_최종.md)
3. [Basys 3 사용법](EventSense-IP/report/보드_브링업_체크리스트.md)
4. [bitstreams 안내](EventSense-IP/bitstreams/README.md)
5. [코드 구조 설명서](EventSense-IP/report/코드_구조_설명서.md)

## 확인된 결과

- Python·MATLAB 교차검증 완료
- Verilog RTL 2,000샘플 × 5신호 자동 비교 PASS
- Basys 3 구현: LUT 259개(1.25%), FF 221개(0.53%), WNS +2.235 ns
- FSR + Pmod AD1 + UART 실측 완료
- 60초 동안 60,000샘플 중 1,134개 이벤트만 전송
- 원시 16-bit 전송 대비 통신량 97.165% 절감
- 0.520~1.501 N 범위의 독립 힘 검증 MAE 0.101 N
- 50 g 반복 CV 4.531%, 1분/10분 드리프트 2.702%/8.385%

통신량 실측은 [실측 기록](EventSense-IP/report/검증기록/실측_2026-07-13.md),
정량 하중 결과는 [정량 힘 최종 검증 결과](EventSense-IP/report/검증기록/정량_힘_최종_검증_결과_2026-07-18.md)에 있다.

## 1차 과제와의 연결

EventSense-IP의 "변화가 있을 때만 전송한다"는 원리는 AER의 데이터 감축 원리와 같다.
1차 과제 보고서에서 이 실측 데이터와 검증 방법론을 근거로 재사용한다.

## 참고

Vivado·xsim이 만드는 로그(`xsim.log`, `xelab.log`, `*.jou`, `xsim.dir/` 등)는
지웠다. 시뮬레이션을 다시 돌리면 재생성되며 git에서도 무시된다.
