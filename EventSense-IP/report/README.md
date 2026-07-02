# Report 폴더 안내

프로젝트 문서는 전부 이 폴더에 모여 있다. 용도별로 아래 순서로 보면 된다.

## 지금 상황이 궁금할 때

| 문서 | 내용 |
| --- | --- |
| [project_status.md](project_status.md) | **현재 진행 현황 + 남은 작업 계획** (가장 먼저 볼 문서) |
| [project_guide_ko.md](project_guide_ko.md) | 프로젝트 전체 설명서 — 뭘 만들었고 발표 때 뭐라고 말할지 |

## 발표/심사 대비 자료

| 문서 | 내용 |
| --- | --- |
| [hardware_summary.md](hardware_summary.md) | FPGA 리소스/타이밍 수치 요약 (심사관용 한 장) |
| [performance_metrics.md](performance_metrics.md) | 알고리즘 성능지표 (Python 기준) |
| [performance_metrics_matlab.txt](performance_metrics_matlab.txt) | 같은 지표의 MATLAB 교차검증 결과 |
| [rtl_source_strategy.md](rtl_source_strategy.md) | 수동 RTL vs HDL Coder 산출물 — 어느 쪽이 최종인지 방어 논리 |
| [block_diagram.mmd](block_diagram.mmd) / [result_graphs.svg](result_graphs.svg) / [matlab_result_graphs.png](matlab_result_graphs.png) | 블록도와 결과 그래프 |

## 작업할 때 보는 문서

| 문서 | 내용 |
| --- | --- |
| [bringup_checklist.md](bringup_checklist.md) | 보드 도착 후 따라 하는 브링업 체크리스트 |
| [matlab_simulink_hdl_workflow.md](matlab_simulink_hdl_workflow.md) | MATLAB → Simulink → HDL Coder → Vivado 작업 절차 |
| [purchase_list.md](purchase_list.md) | 구매 목록 |

## 하위 폴더

- `verification/` — 검증 기록 (RTL self-check, HDL Coder 결과, 버그 수정 이력). 심사 때 "검증을 제대로 했다"는 근거.
- `word/` — 제출용 Word(.docx) 변환본
- `archive/` — 지난 계획서 등 이제 안 보는 문서 (기록용으로만 보관)
