# 제27회 대한민국 반도체설계대전 — EventSense-IP

이 작업공간에는 대회 원본 자료와 실제 출품 프로젝트만 남겨 두었다.
현재 기준일은 2026-07-19이며, 알고리즘·RTL·Vivado 구현·Basys 3 실물 검증과 정량 힘 검증까지 완료된 상태다.

## 지금 먼저 볼 것

1. 제출 준비: [제출 체크리스트](EventSense-IP/report/대회제출/제출_체크리스트.md)
2. 최종 설명 원고: [설계결과물 설명서](EventSense-IP/report/대회제출/설계결과물_설명서_최종.md)
3. 보드 다시 사용하기: [Basys 3 사용법](EventSense-IP/report/보드_브링업_체크리스트.md)
4. 보드에 올릴 파일: [bitstreams 안내](EventSense-IP/bitstreams/README.md)
5. 코드 위치 이해하기: [코드 구조 설명서](EventSense-IP/report/코드_구조_설명서.md)

## 현재 확인된 결과

- Python·MATLAB 교차검증 완료
- Verilog RTL 2,000샘플 × 5신호 자동 비교 PASS
- Basys 3 구현: LUT 259개(1.25%), FF 221개(0.53%), WNS +2.235 ns
- FSR + Pmod AD1 + UART 실측 완료
- 60초 동안 60,000샘플 중 1,134개 이벤트만 전송
- 원시 16-bit 전송 대비 통신량 97.165% 절감
- 0.520~1.501 N 범위의 독립 힘 검증 MAE 0.101 N
- 50 g 반복 CV 4.531%, 1분/10분 드리프트 2.702%/8.385%

통신량 실측은 [실측 기록](EventSense-IP/report/검증기록/실측_2026-07-13.md), 정량 하중 결과는 [정량 힘 최종 검증 결과](EventSense-IP/report/검증기록/정량_힘_최종_검증_결과_2026-07-18.md)에 있다.

## 폴더

| 폴더 | 내용 |
| --- | --- |
| [EventSense-IP](EventSense-IP/) | RTL, 시뮬레이션, FPGA 빌드 스크립트, 보고서 전체 |
| [대회자료](대회자료/) | 공고문·신청서·평가 결과 원본 PDF |

임시 집필 폴더, 과거 초안, 교체 전 백업, Vivado/MATLAB 캐시는 정리했다. 다시 생성되는 파일은 각 하위 README의 명령으로 복구할 수 있다.
