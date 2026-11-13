# 대회 서버 실행 묶음

개정판 RTL을 대회 서버(Xcelium·Genus·Innovus, gsclib045)에서 돌리는 스크립트입니다. 최종안은 면적 축소판(`rtl_area/`)이고, 비교용으로 프레임 동기판(`rtl/`)도 같은 흐름으로 돌릴 수 있습니다. 이 클라우드 작업 환경에서는 서버에 SSH로 접속할 수 없어서(22번 포트 차단, 접속 정보 없음) 팀원이 직접 실행합니다.

## 1. 서버로 복사 (PC PowerShell)

저장소를 이 브랜치로 맞춘 뒤, 저장소 최상위 폴더에서 실행합니다. 대상 폴더(`fs_rev`)가 아직 없어야 그 이름으로 복사됩니다.

```powershell
git fetch origin
git checkout claude/compassionate-thompson-zrt7ob
git pull
scp -r "03_2차과제_WorldMapper\04_RTL보완" aiasic26410@210.126.11.74:/home/data/aiasic26410/nexus_aer_2026_phase2/fs_rev
```

## 2. 실행 (서버)

```csh
cd /home/data/aiasic26410/nexus_aer_2026_phase2/fs_rev
csh server/run_flow.csh check rtl_area
nohup csh server/run_flow.csh all rtl_area >& flow_area.log &
tail -f flow_area.log
```

비교용 프레임 동기판은 같은 방식으로 `csh server/run_flow.csh all rtl`을 실행합니다(보고서는 `reports/rtl/`).

- `check`는 PDK 파일과 툴 경로를 확인합니다. `FS_CHECK_PASS`가 나와야 합니다.
- 전체 실행은 접속이 끊겨도 계속 돌도록 `nohup`으로 띄웁니다. `tail -f`는 Ctrl+C로 빠져나와도 실행에 영향이 없습니다.
- 끝나면 `FS_FLOW_DONE`이 찍히고 `reports/rtl_area/summary.txt`에 결과가 모입니다.
- 단계별 실행: `csh server/run_flow.csh rtl|genus|innovus|post|summary rtl_area`. Genus까지 끝난 뒤 Innovus부터 다시 돌릴 때는 `pnr`(Innovus → post → summary)을 씁니다.

| 단계 | 내용 | 통과 표시 |
|---|---|---|
| check | PDK(`../pdk/gsclib045_all_v4.7/gsclib045`)와 툴 확인 | `FS_CHECK_PASS` |
| rtl | Xcelium RTL: 지시형 TB, 공식 롤 녹화 12프레임을 모델 출력과 비트 비교 | `FRAME_SYNC_TEST_PASS`, `FS_CMP_PASS rtl_stream` |
| genus | 합성(초안과 같은 설정, slow 코너, 200 MHz) | `FS_GENUS_PASS` |
| innovus | 배치·배선. setup은 slow, hold는 fast 코너. SDF는 RECREM 분리 | `FS_INNOVUS_PASS` |
| post | 배선 후 넷리스트+SDF로 같은 12프레임. MTM MAXIMUM(slow), MINIMUM(fast) 두 번 | `FS_CMP_PASS postsim_slow/fast` |
| summary | `reports/<rtl 폴더>/summary.txt` 작성 | `FS_FLOW_DONE` |

## 3. 결과 보내기

1. `cat reports/rtl_area/summary.txt` 내용을 채팅에 붙여 넣거나 캡처해서 보냅니다. PPT에 필요한 숫자는 이 파일에 다 있습니다.
2. 전체 보고서는 서버에서 `csh server/pack_reports.csh rtl_area`로 `fs_reports_rtl_area.tgz`를 만듭니다. PC로 받은 뒤 이 폴더의 `results/`에 올립니다. GitHub 웹에서 Add file → Upload files를 써도 됩니다. 제출 묶음(`../../06_제출/make_package.py`)이 이 파일을 씁니다.

```powershell
scp aiasic26410@210.126.11.74:/home/data/aiasic26410/nexus_aer_2026_phase2/fs_rev/fs_reports_rtl_area.tgz .
```

## 실행 결과 (2026-10-17, snu.polaris.04)

| 실행 | 바꾼 것 | 결과 |
|---|---|---|
| 1차 22:38 ([기록](results/run1_2026-10-17_summary.txt)) | Innovus 스크립트 v3 | setup +0.024 ns, hold −0.000 ns(1경로), DRC 1, slow post-sim에서 reset 중 hold 위반 1건 |
| **2차 23:38 ([기록](results/run2_2026-10-17_summary.txt), 최종)** | v4: hold 목표 여유 10 ps, `ecoRoute -fix_drc`, TB 클록 20 ns 뒤 시작 | setup +0.028 ns, hold +0.009 ns, DRC 0, 연결 0, slow·fast post-sim 비트 일치·위반 0 |

두 실행 모두 RTL 단계(지시형 TB, 12프레임 비트 비교)와 Genus 결과(셀 면적 10,352.7 µm², 플립플롭 558)가 같습니다. 2차 배치배선 결과는 셀 면적 11,572.3 µm², 밀도 69.3%, 전력 0.981 mW입니다.

## 초안 서버 흐름에서 바꾼 점

| 항목 | 초안 | 이 묶음 |
|---|---|---|
| post-sim 입력 | 패킷 2개 스모크 테스트 | 공식 롤 녹화 12프레임(25만 word, 이벤트 98만, 5.3° 회전), 10% `mem_ready` stall, 모델과 비트 비교 |
| SDF MTM | `TYPICAL`. SDF typ 칸이 비어 있어 타이밍 체크 0/3,947 적용 | slow `MAXIMUM`, fast `MINIMUM` |
| RECREM | 합쳐서 출력. 셀 모델에 `$recrem`이 없어 215건 적용 실패(`SDFNET`) | `write_sdf -recrem split`. RECOVERY 361개는 적용. REMOVAL 361개는 셀 모델의 `$hold(CK, RN)`과 짝이 맞지 않아 모델 기본값으로 검사 |
| hold | slow 코너만 | fast 코너 추가, CTS 후와 배선 후 hold 최적화(목표 여유 10 ps) |
| 배선 후 최적화 | 없음(`optDesign -postCTS`까지) | setup·hold 최적화(`optDesign -postRoute`, `-hold`) 뒤 `ecoRoute -fix_drc`로 DRC 정리 |
| max fanout | 49개 넷 위반이 남음 | `setOptMode -fixFanoutLoad true` |
| TB 입출력 시점 | negedge에 입력, 1 ns 뒤 판정 | SDC와 같게 상승 에지 후 0.5 ns에 입력, 다음 에지 0.5 ns 전에 판정. 클록은 20 ns 뒤 시작(time-zero X가 정착한 뒤 첫 에지) |

## 파일

- `run_flow.csh`: 전체 흐름. 두 번째 인자로 다른 RTL 폴더를 지정할 수 있습니다. `FS_CLOCK_GATING=1`이면 Genus가 클록 게이팅을 넣고 보고서 폴더에 `_cg`가 붙습니다.
- `genus_fs.tcl`, `innovus_fs_pnr.tcl`, `constraints.sdc`(초안과 같음)
- MMMC 파일은 `run_flow.csh`가 `reports/<rtl 폴더>/innovus/mmmc.tcl`로 씁니다. fast 라이브러리가 있으면 hold 뷰에 넣고, 어떤 라이브러리를 썼는지 `fs_mmmc.txt`에 남깁니다.
- `innovus_fs_pnr.tcl`은 초안 스크립트처럼 주석과 여러 줄 블록 없이 한 줄 명령만 씁니다. 블록이 있던 첫 판은 대회 서버의 Innovus 23.14가 `missing close-brace`로 거부했습니다.
- `compare_slice.csh`, `summary.csh`, `pack_reports.csh`
- `vectors/roll12*`: `2026-09-22-16-42-44-DELTA`의 global frame 769–780. `../../03_월드맵/scripts/make_slice.py`로 만들었습니다. 기대 출력은 정시 호스트 기준 모델 출력이고, stall이 있어도 같습니다.

이 흐름은 먼저 클라우드 환경에서 확인했습니다. tcsh와 가짜 툴을 썼고 RTL 단계만 Icarus로 실제 실행했습니다. 그다음 대회 서버에서 전체를 실행했습니다(위 실행 결과). 서버마다 다를 수 있는 옵션(`-fixFanoutLoad`, `-holdTargetSlack`, `ecoRoute -fix_drc`, `write_sdf`의 뷰 지정)은 한 줄 `catch`로 감쌌습니다. 실패하면 `FS_WARN`을 남기고 다음 단계로 넘어갑니다.
