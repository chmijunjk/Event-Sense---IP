# Report 폴더 안내

프로젝트 문서는 전부 이 폴더에 모여 있다. 용도별로 아래 순서로 보면 된다.

## 대회 제출물 (마감 2026-07-23 17:00)

| 문서 | 내용 |
| --- | --- |
| [대회제출/제출_체크리스트.md](대회제출/제출_체크리스트.md) | 제출물 구성·서식 규칙·마감 역산 일정 |
| [대회제출/설계작품_요약서_초안.md](대회제출/설계작품_요약서_초안.md) | (붙임 1) 요약서 2p 초안 |
| [대회제출/설계결과물_설명서_초안.md](대회제출/설계결과물_설명서_초안.md) | (붙임 2) 설명서 초안 — 개요/기술설명/기술요약 |

## 지금 상황이 궁금할 때

| 문서 | 내용 |
| --- | --- |
| [진행현황_및_남은계획.md](진행현황_및_남은계획.md) | **현재 진행 현황 + 남은 작업 계획** (가장 먼저 볼 문서) |
| [프로젝트_전체_설명서.md](프로젝트_전체_설명서.md) | 프로젝트 전체 설명서 — 뭘 만들었고 발표 때 뭐라고 말할지 |

## 발표/심사 대비 자료

| 문서 | 내용 |
| --- | --- |
| [하드웨어_성능_요약.md](하드웨어_성능_요약.md) | FPGA 리소스/타이밍 수치 요약 (심사관용 한 장) |
| [performance_metrics.md](performance_metrics.md) | 알고리즘 성능지표 (Python 기준, 스크립트 자동생성) |
| [performance_metrics_matlab.txt](performance_metrics_matlab.txt) | 같은 지표의 MATLAB 교차검증 결과 (자동생성) |
| [RTL_소스_전략.md](RTL_소스_전략.md) | 수동 RTL vs HDL Coder 산출물 — 어느 쪽이 최종인지 방어 논리 |
| [block_diagram.mmd](block_diagram.mmd) / [result_graphs.svg](result_graphs.svg) / [matlab_result_graphs.png](matlab_result_graphs.png) | 블록도와 결과 그래프 |

## 작업할 때 보는 문서

| 문서 | 내용 |
| --- | --- |
| [보드_조립_및_실험_계획.md](보드_조립_및_실험_계획.md) | **보드 도착 후 조립·실험·촬영 마스터 플랜** (배선표, 예측표, 단계별 절차) |
| [보드_브링업_체크리스트.md](보드_브링업_체크리스트.md) | 비트스트림 다운로드 등 프로그래밍 절차 |
| [MATLAB에서_보드까지_작업절차.md](MATLAB에서_보드까지_작업절차.md) | MATLAB → Simulink → HDL Coder → Vivado 작업 절차 |
| [구매_목록.md](구매_목록.md) | 구매 목록 |

## 하위 폴더

- `검증기록/` — 검증 기록 (RTL 셀프체크, [시나리오 5종 결과](검증기록/시나리오_검증_결과.md), HDL Coder 결과, 버그 수정 이력). 심사 때 "검증을 제대로 했다"는 근거.
- `제출용_워드/` — 제출용 Word(.docx) 변환본
- `archive/` — 지난 계획서 등 이제 안 보는 문서 (기록용으로만 보관)

## 파일명이 영어인 것들

`performance_metrics.*`, `result_graphs.svg`, `matlab_result_graphs.png`, `simulink_run_summary.txt`는
`sim/`, `matlab/`, `simulink/` 스크립트가 **자동으로 생성/갱신하는 파일**이라 이름을 바꾸면 안 된다.
