# 문서 안내

이 폴더에는 현재 사용할 최종 문서와 검증 근거만 남겼다. 과거 초안·백업·구매계획·완료된 작업계획은 제거했다.

## 1. 대회 제출

| 문서 | 용도 |
| --- | --- |
| [제출 체크리스트](대회제출/제출_체크리스트.md) | 가장 먼저 확인할 남은 제출 작업 |
| [설계작품 요약서 최종 원고](대회제출/설계작품_요약서_최종.md) | 03 Word 문서의 원고 |
| [설계결과물 설명서 최종 원고](대회제출/설계결과물_설명서_최종.md) | 04 Word 문서의 원고 |
| [대회제출 폴더](대회제출/) | 실제 제출용 Word 5종과 최종 원고 |

## 2. 프로젝트 설명

| 문서 | 용도 |
| --- | --- |
| [프로젝트 전체 설명서](프로젝트_전체_설명서.md) | 비전공자도 읽을 수 있는 전체 설명 |
| [코드 구조 설명서](코드_구조_설명서.md) | 파일별 역할과 데이터 흐름 |
| [RTL 소스 전략](RTL_소스_전략.md) | 수동 RTL과 HDL Coder 결과의 역할 구분 |
| [하드웨어 성능 요약](하드웨어_성능_요약.md) | LUT·FF·타이밍·전력 근거 |
| [Basys 3 사용법](보드_브링업_체크리스트.md) | 스위치 데모, AD1 배선, UART 기록 절차 |

## 3. 검증 근거

| 자료 | 내용 |
| --- | --- |
| [실측 기록](검증기록/실측_2026-07-13.md) | Basys 3 + Pmod AD1 + FSR 60초 시험 |
| [정량 힘 최종 검증 결과](검증기록/정량_힘_최종_검증_결과_2026-07-18.md) | 50~150 g 교정·독립 검증, 반복성·히스테리시스·드리프트·접촉 시험 |
| [정량 힘 검증 프로토콜](검증기록/정량_힘_검증_프로토콜_2026-07-18.md) | 최종 고정 구조와 분석·제외 기준 |
| [정량 힘 검증 완료 엑셀](검증기록/EventSense_정량_힘_검증_완료_20260718.xlsx) | 16진수 ADC→질량·힘 변환 및 전체 정량 결과 |
| [검증기록 폴더](검증기록/) | HDL Coder, RTL self-check, 시나리오, 버그 수정, 전체 재검증 |
| [performance_metrics.md](performance_metrics.md) | Python 성능지표 |
| [performance_metrics_matlab.txt](performance_metrics_matlab.txt) | MATLAB 교차검증 |
| [result_graphs.svg](result_graphs.svg) | Python 결과 그래프 |
| [matlab_result_graphs.png](matlab_result_graphs.png) | MATLAB 결과 그래프 |
| [block_diagram.mmd](block_diagram.mmd) | 블록도 원본 |

performance_metrics.*, 그래프, simulink_run_summary.txt는 스크립트 실행 시 갱신되는 작은 최종 결과라 보관한다. 대용량 캐시와 중간 빌드 파일은 보관하지 않는다.
