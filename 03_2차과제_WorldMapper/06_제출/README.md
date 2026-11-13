# 06 제출 — 결과물 폴더와 1쪽 안내문

제출 기준(`../../00_대회공통/2차_제출기준_2026-10-30.md`)에 따라 "ID, 팀명, 결과물 폴더 구성"을 한 쪽 안내문으로 만듭니다. 오리엔테이션에 적힌 2차 결과물(회로도, Layout, Po-Sim 결과, 기능 점검 결과, 자체 면적, 전력소모, 설계 결과 분석 자료, 최종 발표자료)은 폴더 하나로 묶습니다.

| 파일 | 내용 |
|---|---|
| `NEXUS_2차_제출안내.pdf`, `.docx` | 1쪽 안내문. `make_guide.py`로 만들고, ID와 수치는 스크립트 위쪽 표에서 고칩니다 |
| `make_package.py` | 결과물 폴더 `NEXUS_2차_결과물/`, `MANIFEST.txt`(크기·SHA-256), ZIP을 만듭니다 |
| `render_layout.py` | Innovus DEF로 배치배선 그림 `img/layout.png`를 그립니다. 셀은 블록별(디코더, 프레임 동기, 매퍼, 기타) 색입니다 |
| `render_slides.py` | 발표자료의 구조도 4장(4, 6, 12, 14쪽)을 `img/블록도_*.png`로 뽑습니다 |
| `lo_pdf.py` | LibreOffice PDF 변환. LibreOffice가 한글과 숫자 사이에 넣는 간격("제 27 회")을 없앱니다 |

**상태 (2026-10-30 제출 완료):** 최종 서버 실행의 보고서 묶음이 `../04_RTL보완/server/results/fs_reports_rtl_area.tgz`에 있습니다. 이걸로 만든 결과물 폴더(파일 120개, ZIP 약 13 MB)를 PPT, 1쪽 안내문, 발표 영상과 함께 구글폼으로 제출했습니다. 영상 파일은 저장소에 넣지 않았습니다.

## 만드는 순서

1. 서버에서 최종 실행의 보고서를 묶습니다(`04_RTL보완` 폴더에서 `csh server/pack_reports.csh rtl_area` → `fs_reports_rtl_area.tgz`).
2. tgz를 PC로 받아 이 저장소의 `04_RTL보완/server/results/`에 올립니다.
3. `python3 make_guide.py`: 안내문 수치가 최종 실행과 같은지 확인합니다.
4. `python3 make_package.py ../04_RTL보완/server/results/fs_reports_rtl_area.tgz --video <발표영상.mp4> --out <출력 폴더>`
   - 빠진 파일이 있으면 목록을 출력하고 ZIP은 만들지 않습니다.
   - DEF가 있으면 `img/layout.png`를 새로 그립니다.

## 폴더 구성

| 폴더 | 내용 | 제출 항목 |
|---|---|---|
| `00_제출안내_NEXUS.pdf` | 1쪽 안내문 | — |
| `01_발표자료` | 발표자료(18쪽), 대본, 발표 영상 | 최종 발표자료 |
| `02_회로도` | 최종 RTL 4개(`rtl_area`), 블록도 4장, Genus gate-level 넷리스트 | 회로도 |
| `03_기능점검` | 테스트벤치 2개, 서버 Xcelium RTL 로그, 공식 녹화 3개 비트 비교 로그(`../04_RTL보완/results/official`), world map 그림 | 기능 점검 결과 |
| `04_합성` | Genus 보고서, SDC, 로그 | 자체 면적, 전력소모 |
| `05_Layout` | GDS, DEF, `layout.png`, post-route 넷리스트·SDF, Innovus 보고서(setup·hold, DRC, 연결, 면적, 전력) | Layout, 자체 면적, 전력소모 |
| `06_PostSim` | slow(MTM MAXIMUM)·fast(MINIMUM) 코너 로그와 비트 비교 결과 | Po-Sim 결과 |
| `07_설계분석` | `summary.txt`, 설계 설명(`04_RTL보완/README.md`), 서버 흐름, world map 처리 과정 | 설계 결과 분석 자료 |
| `08_재현스크립트` | 저장소와 같은 경로 구조의 `04_RTL보완`(RTL, TB, 서버 스크립트, 벡터)과 `03_월드맵/scripts`, 프레임별 방향값 CSV | 재현용 |

`08_재현스크립트`는 저장소와 경로 구조가 같습니다. 그래서 `run_flow.csh`와 `run_rtl.py --design frame_sync_area`를 고치지 않고 그대로 실행할 수 있습니다. 공식 녹화 원본(zip)은 주최측 자료라 넣지 않습니다.

## 확인할 것

- **ID**: 안내문에는 대회 서버 계정 `aiasic26410`을 적었습니다. 주최측이 말한 ID가 참가 번호처럼 다른 값이면 `make_guide.py`의 `INFO`를 고칩니다.
- **발표 영상**은 팀이 녹화해 `--video`로 넣습니다. 대본은 `../05_발표자료/NEXUS_2차_발표대본.md`입니다.
- 필요한 도구: Python 3.12 이상, python-docx, Pillow, LibreOffice, poppler-utils(`pdftoppm`, `pdfinfo`)
