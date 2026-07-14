# 제27회 대한민국 반도체설계대전 준비

## 폴더 구성

| 폴더 | 내용 |
| --- | --- |
| `EventSense-IP/` | 출품작 프로젝트 전체 (RTL, 시뮬레이션, Vivado, 문서) |
| `대회자료/` | 공고문, 참가신청서, 지난 대회 평가 결과 PDF |

## EventSense-IP 내부 구성

| 폴더 | 내용 |
| --- | --- |
| `rtl/` | 최종 제출용 수동 Verilog RTL (4개 모듈) |
| `tb/` | 테스트벤치 (Python 골든 모델과 자동 비교하는 self-check 포함) |
| `sim/` | Python 알고리즘 골든 모델, 데이터 생성/검증 스크립트 |
| `matlab/`, `simulink/`, `hdl_codegen/` | MATLAB 교차검증, Simulink 모델, HDL Coder 산출물 |
| `fpga/basys3/` | Basys 3 보드용 top 래퍼와 핀 제약(XDC) |
| `vivado/` | 합성/비트스트림 스크립트, 근거 리포트 사본 (`synthesis_reports/`) |
| `data/` | 합성 센서 데이터와 골든 벡터 |
| `report/` | **모든 문서** — [report/README.md](EventSense-IP/report/README.md)에서 안내 |

## 어디서부터 볼까

1. 현재 상황: [진행현황_및_남은계획.md](EventSense-IP/report/진행현황_및_남은계획.md)
2. 프로젝트 설명: [프로젝트_전체_설명서.md](EventSense-IP/report/프로젝트_전체_설명서.md)
3. 코드가 궁금하면: [코드_구조_설명서.md](EventSense-IP/report/코드_구조_설명서.md) — 파일별 역할·데이터 흐름·정리 규칙
4. 보드 도착하면: [보드_브링업_체크리스트.md](EventSense-IP/report/보드_브링업_체크리스트.md)
