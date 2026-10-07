# 정량 힘 검증 원시 데이터

이 폴더에는 2026-07-18 최종 고정 구조의 공식 결과를 재현하는 BIN·CSV만 보관한다. 초기 고정 실패, 예비 하중 시험과 중복 출력은 팀원 버전 정리 과정에서 제외했다.

| 폴더 | 내용 |
| --- | --- |
| `calibration_final_fixture/` | R1~R3 교정, R4~R5 독립 검증 |
| `repeatability_50g_final_fixture/` | 50 g 반복 5회(첫 파일 4회 + `R5/` 1회) |
| `drift_1min/R2/` | 1분 공식 반복 중 첫 회차 원본·재디코딩 CSV — 기본 CSV(22,707행)는 캡처 중단된 부분 파일이며, 전체본은 `.decoded.csv`(BIN 109,972패킷 재해석본)를 사용할 것 |
| `drift_1min_final_fixture/` | 1분 반복 R2, 실패 R3, 재측정 R3_retry |
| `drift_10min_final_fixture/` | 100 g 10분 지속 하중 |
| `contacts_30_final_fixture/` | 손가락 의도 접촉 30회 |

공식 수치와 제외 기준은 [정량 힘 최종 검증 결과](../report/검증기록/정량_힘_최종_검증_결과_2026-07-18.md), 분석 방법은 [정량 힘 검증 프로토콜](../report/검증기록/정량_힘_검증_프로토콜_2026-07-18.md)을 따른다. BIN은 UART 원본, CSV는 동일 원본을 해석한 1 kHz 샘플이다.

주요 재계산 예:

```powershell
python sim/analyze_characterization.py captures/drift_10min_final_fixture/R1/characterization_20260718_233807.csv --mode drift
python sim/analyze_characterization.py captures/contacts_30_final_fixture/finger_R1/characterization_20260718_235550.csv --mode contacts --expected 30 --press-threshold 500 --release-threshold 250 --confirm-samples 50
```
