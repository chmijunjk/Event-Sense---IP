# AER 결과 재현 방법

이 문서는 제출본의 RTL 기능 검증과 Genus 합성 결과를 같은 조건으로 다시 만드는 절차를 정리한다. 모든 명령은 `02_1차과제_AER` 디렉터리를 현재 위치로 둔 상태에서 실행한다.

> 보안 주의: 서버 비밀번호, 서버 주소, 계정명, SSH 키·설정은 소스, 스크립트, 로그, 화면 캡처와 제출 압축파일에 넣지 않는다. 이 문서도 접속정보를 의도적으로 생략한다. 서버 접속은 대회에서 별도로 안내한 방법만 사용한다.

## 1. 재현 범위

기능 회귀시험은 아래 다섯 테스트벤치를 실행한다.

| 구분 | 테스트벤치 | 핵심 검증 |
|---|---|---|
| Flat 비교 | `tb/tb_aer_flat_compare.sv` | V0/V1 기능, backpressure, RR 공정성, sparse wrap, stall 중 reset |
| V1 FIFO | `tb/tb_aer_v1_fifo.sv` | FIFO 순서, full 동시 pop/push, stall·reset, 깊이별 동작 |
| V2 codec | `tb/tb_aer_frame_codec.sv` | frame TX/RX, burst 압축, backpressure |
| malformed RX | `tb/tb_aer_frame_rx_malformed.sv` | 비정상 프레임 오류 계수, ghost event 방지, 정상 복구 |
| 통합 비교 | `tb/tb_aer_integrated_compare.sv` | V1-row-F0와 V2-F0의 end-to-end event 동일성 및 전송량 비교 |

합성 비교 대상은 16×16 설정의 다음 다섯 top이다.

- `aer_v0_top`
- `aer_v1_top`
- `aer_v1_fifo_top`
- `aer_v1_row_top`
- `aer_v2_top`

## 2. Windows: Vivado XSim 전체 회귀시험

### 준비

- PowerShell에서 실행한다.
- Vivado/XSim 실행 파일 디렉터리가 PATH에 있거나 `AER_VIVADO_BIN` 환경변수로 지정되어 있어야 한다.
- 환경변수를 쓰지 않으려면 `-VivadoBin` 인자로 같은 디렉터리를 전달할 수 있다.

### 실행

```powershell
Set-Location <AER_프로젝트_루트>
.\scripts\run_final_regression_xsim.ps1
```

Vivado 실행 파일 디렉터리를 직접 지정할 때는 다음과 같이 실행한다.

```powershell
.\scripts\run_final_regression_xsim.ps1 -VivadoBin '<Vivado_bin_디렉터리>'
```

정상 종료 시 마지막 줄은 다음과 같다.

```text
AER_FINAL_XSIM_PASS cases=5
```

개별 테스트의 기대 PASS marker는 다음과 같다.

| 테스트 | 기대 marker |
|---|---|
| Flat 비교 | `AER_FLAT_COMPARE_PASS` |
| V1 FIFO | `AER_V1_FIFO_PASS depth=1`, `depth=3`, `depth=4` 각각 1회 |
| V2 codec | `AER_CODEC_TEST_PASS` |
| malformed RX | `AER_RX_MALFORMED_PASS` |
| 통합 비교 | `AER_INTEGRATED_COMPARE_PASS` |

XSim 로그는 `reports/flat_compare_xsim.log`, `reports/v1_fifo_xsim.log`, `reports/v2_codec_xsim.log`, `reports/rx_malformed_xsim.log`, `reports/integrated_compare_xsim.log`에 생성된다. 중간 산출물은 `build/xsim/` 아래에 만들어진다.

## 3. NEXUS 서버: Xcelium 전체 회귀시험

대회 서버에 정상적으로 접속한 뒤, 배정된 Cadence 환경 설정 파일이 있는 상태에서 실행한다. 스크립트가 `~/control_digi.cshrc`를 확인하고 불러온다.

```csh
cd <AER_프로젝트_루트>
csh scripts/run_final_regression_xrun.csh
```

정상 종료 시 마지막 PASS marker는 다음과 같다.

```text
AER_FINAL_XRUN_PASS cases=5 reports=<report_dir>
```

서버 회귀시험도 `AER_FLAT_COMPARE_PASS`, `AER_V1_FIFO_PASS`, `AER_CODEC_TEST_PASS`, `AER_RX_MALFORMED_PASS`, `AER_INTEGRATED_COMPARE_PASS`를 모두 확인한 뒤 최종 marker를 출력한다. 로그 파일은 다음과 같다.

- `reports/flat_compare_xrun_final.log`
- `reports/v1_fifo_xrun.log`
- `reports/v2_codec_xrun_final.log`
- `reports/rx_malformed_xrun.log`
- `reports/integrated_compare_xrun.log`

주의: Windows XSim의 FIFO 회귀시험은 깊이 1/3/4를 모두 실행하지만, 이 최종 Xcelium 스크립트는 `aer_v1_fifo_top`의 기본 깊이 4를 검증한다.

## 4. NEXUS 서버: Genus 합성

### 실행

```csh
cd <AER_프로젝트_루트>
csh scripts/run_system_genus.csh
```

스크립트는 다섯 top을 동일한 10.0 ns clock 조건으로 순차 합성한다. 정상 종료 시 각 top에 대해 다음 marker가 출력된다.

```text
AER_SYSTEM_TOP_PASS top=<top> reports=<report_dir>
```

전체 정상 종료 marker는 다음과 같다.

```text
AER_SYSTEM_GENUS_PASS clock_ns=10.0
```

각 top의 산출물은 `reports/genus_system/<top>/clock_10p000ns/`에 생성된다.

| 산출물 | 의미 |
|---|---|
| `check_design.rpt` | unresolved reference와 empty module 확인 |
| `area.rpt` | 합성 셀 면적 |
| `timing.rpt` | 최대 경로 타이밍 보고서 |
| `power_vectorless.rpt` | vectorless 전력 추정 |
| `qor.rpt` | TNS 및 violating path 등 QoR 요약 |
| `<top>_mapped.v` | mapped netlist |
| `<top>_mapped.sdc` | 합성 제약 |
| `run_metadata.txt` | top, clock, library, power/boundary 조건 |
| `timing_pass.marker` | 해당 top의 자동 검증 통과 기록 |

`timing_pass.marker`의 내용은 다음 형식이다.

```text
AER_SYSTEM_TIMING_PASS top=<top> clock_ns=10.0 power=vectorless
```

PASS marker는 보고서 존재, design link, TNS 0, violating path 0을 스크립트가 확인했다는 뜻이다. 단, 10.0 ns 제약에서 통과했다는 뜻이지 최대 동작 주파수(Fmax)를 구했다는 뜻은 아니다.

Liberty 파일은 기본 프로젝트 위치를 사용하며, 다른 승인된 파일을 사용할 때만 `AER_LIB_PATH`로 지정한다. 비교 결과를 제출할 때는 모든 top에 같은 library/PVT, clock, I/O delay, uncertainty와 합성 조건을 사용해야 한다.

## 5. 비교 경계와 해석 주의

- `aer_v1_row_top`은 **V1-row-F0** 기준선이다. V2와 같은 row batcher를 쓰되 일반 flat address를 내보낸다.
- `aer_v2_top`은 **V2-F0** 송신기다. row head 뒤에 column token을 보내는 frame 전송을 사용한다.
- 통합 V1-row/V2 비교에서 두 top의 FIFO 깊이는 모두 0(F0)이다. `aer_v1_fifo_top`은 별도의 V1 FIFO 비용·동작 기준선이며 통합 V1-row/V2 비교에 FIFO가 포함되었다는 뜻이 아니다.
- V2의 `aer_frame_rx`는 테스트벤치에서 decoding 검증에 사용되지만 Genus system 합성 경계에는 포함되지 않는다. 합성 metadata의 경계는 `boundary=transmitter_only`이다.
- row batcher의 `req_ack`는 선택된 행에 snapshot된 여러 column 요청을 한 번에 acknowledge할 수 있는 multi-hot 신호다.
- `power_vectorless.rpt`는 switching activity 파일을 사용한 측정값이 아니라 vectorless 추정치다. 실제 workload 기반 전력으로 표현하지 않는다.
- 현재 결과는 Genus 합성 직후의 **pre-layout** 결과다. 배치배선, 추출 배선 기생성분, post-layout STA·전력 결과로 표현하지 않는다.
- 압축률과 payload bit/event를 보고할 때는 payload 기준인지 handshake/control/idle까지 포함한 wire traffic 기준인지 분명히 구분한다.

## 6. 실패 시 확인 순서

1. 최종 PASS marker가 없으면 그보다 앞선 최초 `ERROR` 또는 `FATAL`을 확인한다.
2. XSim은 해당 `reports/*_xsim.log`, Xcelium은 해당 `reports/*_xrun*.log`를 확인한다.
3. Genus는 실패한 top의 `reports/genus_system/<top>/clock_10p000ns/`와 `genus.log`를 확인한다.
4. 서버 환경 파일, simulator/synthesizer 실행 가능 여부와 Liberty 파일 존재 여부를 확인한다.
5. 로그나 오류 화면을 공유하기 전 서버 주소, 계정명, 홈 경로, 라이선스 정보 등 접속·개인정보를 제거한다.

제출 직전에는 [제출전_체크리스트.md](./제출전_체크리스트.md)를 함께 확인한다.
