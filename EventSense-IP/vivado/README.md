# Vivado Flow

## 파일 구성

| 파일 | 용도 |
| --- | --- |
| `create_basys3_project_and_bitstream.tcl` | **메인 빌드 스크립트** — 프로젝트 생성부터 비트스트림까지 한 번에 |
| `run_selfcheck_xsim.bat` | RTL self-check 시뮬레이션 (Python 골든 모델과 자동 비교) |
| `run_synth.tcl` | IP 단독(`eventsense_top`) 합성만 빠르게 돌릴 때 |
| `synthesis_reports/` | **git에 보관하는 근거 리포트 사본** (utilization / timing / power) |
| `build_basys3/` | 실제 빌드 산출물 — git 미추적, 지워도 아래 명령으로 재생성 가능 |

## 비트스트림 재생성

RTL이나 래퍼를 수정했으면 반드시 다시 빌드한다 (약 5~10분):

```powershell
cd EventSense-IP\vivado\build_basys3
C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat -mode batch -source ..\create_basys3_project_and_bitstream.tcl
```

성공하면 마지막에 `CODEX_BIT_RESULT=PASS`가 출력되고 비트스트림은 여기 생긴다:

```text
vivado/build_basys3/eventsense_basys3_project/eventsense_basys3.runs/impl_1/eventsense_basys3_top.bit
```

## 빌드 후 할 일

1. `impl_1/` 안의 아래 3개 리포트를 `synthesis_reports/`에 복사 (git 보관용):
   - `eventsense_basys3_top_utilization_placed.rpt`
   - `eventsense_basys3_top_timing_summary_routed.rpt`
   - `eventsense_basys3_top_power_routed.rpt`
2. 수치가 바뀌었으면 `report/hardware_summary.md` 갱신 (LUT/FF/WNS/Fmax)

## RTL self-check

```powershell
cd EventSense-IP
cmd /c vivado\run_selfcheck_xsim.bat
```

마지막 줄에 `PASS: EventSense RTL matched Python golden model for 2000 samples`가 나와야 한다.
