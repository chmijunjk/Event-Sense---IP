# 1차 과제 — AER 통신 방식 설계

2026 반도체설계경진대회 Digital 트랙 1차 과제
`Bio-mimic Neuron을 위한 AER 통신 방식 설계` 작업 폴더다. **제출 기한 8월 28일(금).**

## 먼저 볼 것

1. [최종 PDF 보고서](04_제출본/NEXUS_AER_1차_보고서.pdf) — 23쪽 전 페이지 검수 완료
2. [개인정보 제거 제출 ZIP](04_제출본/NEXUS_AER_1차_제출패키지.zip) — RTL·TB·스크립트·검증 증거 포함
3. [제출 전 체크리스트](04_제출본/제출전_체크리스트.md) — 완료 항목과 참가자 공지 확인 항목 분리
4. [지금 할 일](03_설계준비/00_지금_할_일.md) — 완료 범위와 제출 전 남은 일
5. [RTL 사양서 초안](03_설계준비/01_RTL_사양서_초안.md) — V0/V1/V2 범위와 프레임 포맷
6. [검증·PPA 계획](03_설계준비/02_검증_PPA_계획.md) — 무엇을 측정해 보일 것인지

과제 원문(오리엔테이션 PDF)과 회의 메모는 상위 폴더의 `00_대회공통/`에 있다.

## 최종 구현 상태 (2026-08-24)

| 구현 단위 | 구현 경계 | 회귀 상태 |
| --- | --- | --- |
| V0 | 16×16 lowest-index fixed, flat 8-bit, FIFO depth 0 | XSim·Xcelium PASS |
| V1-flat-F0 | 256-way flat round-robin, FIFO depth 0 | XSim·Xcelium PASS |
| V1-flat-FIFO | V1-flat 뒤 parameterized FIFO, depth 1/3/4 | XSim d1/d3/d4·Xcelium d4 PASS |
| V1-row-F0 | 공통 `aer_row_batcher` + flat burst TX | 통합 XSim·Xcelium PASS |
| V2-F0 | 같은 `aer_row_batcher` + frame TX + RX 복원 | 통합 XSim·Xcelium PASS |
| RX malformed | 잘못된 tag·범위·재동기화 9건 | XSim·Xcelium PASS |

**FIFO 실험은 V1-flat 경로에만 붙였다. V1-row와 V2는 모두 FIFO depth 0이다.**
따라서 중재 효과는 V0 대 V1-flat-F0, FIFO 비용은 V1-flat-F0 대
V1-flat-FIFO-D4, 프로토콜 효과는 동일 batcher를 쓰는 V1-row-F0 대 V2-F0로
나누어 해석한다.

V0의 지속 요청 두 개는 낮은 index가 512회, 높은 index가 0회 서비스되어
starvation이 재현됐다. 같은 조건에서 V1-flat-F0는 256회씩 서비스했다. V1-row와
V2의 통합 회귀는 row 순서 `0,4,8,15,0,4,8,15`, multi-hot acknowledge,
backpressure 안정성, 전송 중 reset과 clean recovery를 모두 확인했다.

### 100MHz Genus 결과

동일한 45nm Liberty와 100MHz 제약의 pre-layout 결과다.

| top | Cells | Cell area | WNS | Vectorless power |
| --- | ---: | ---: | ---: | ---: |
| V0 | 800 | 1095.084 | +5.0309ns | 7.63186µW |
| V1-flat-F0 | 1709 | 2512.674 | +3.9022ns | 31.8016µW |
| V1-flat-FIFO-D4 | 1819 | 2899.476 | +3.9022ns | 44.137µW |
| V1-row-F0 | 851 | 1438.794 | +5.6674ns | 19.9171µW |
| V2-F0 | 894 | 1483.938 | +5.6824ns | 20.1652µW |

power는 VCD/SAIF가 없는 **vectorless 추정**이고, 배치배선 전이라 net·clock
tree·pad 비용이 빠져 있다. 절대 실리콘 전력이나 에너지 수치로 쓰지 않는다.

통합 k sweep의 payload-only 합계는 34 events에서 V1-row가 34 words/272 bits,
V2가 40 words/240 bits다. `k=3`은 8 bit/event 손익분기점이고 `k>=4`부터 V2가
유리하다. 이 값은 `valid/ready`, 지연·처리량·에너지를 포함하지 않는다.

- [최종 Word 보고서](04_제출본/NEXUS_AER_1차_보고서.docx)
- [최종 XSim 전체 회귀 콘솔](reports/run_final_regression_xsim_console.txt)
- [서버 최종 원본 증거 보관 폴더](reports/snu_final/) — 운영 경로가 있으므로 제출 ZIP에는 개인정보 제거본만 포함
- [V1 FIFO XSim 로그](reports/v1_fifo_xsim.log)
- [V1-row/V2 통합 XSim 로그](reports/integrated_compare_xsim.log)
- [RX malformed XSim 로그](reports/rx_malformed_xsim.log)

## 바로 재현

로컬 Windows PowerShell에서:

```powershell
./scripts/run_flat_compare_xsim.ps1
./scripts/run_v2_codec_xsim.ps1
./scripts/run_v1_fifo_xsim.ps1
./scripts/run_integrated_compare_xsim.ps1
./scripts/run_rx_malformed_xsim.ps1
./scripts/run_final_regression_xsim.ps1
```

대회 서버의 프로젝트 루트에서:

```csh
./scripts/run_flat_compare_xrun.csh
./scripts/run_v2_codec_xrun.csh
./scripts/run_final_regression_xrun.csh
./scripts/run_system_genus.csh
```

서버 스크립트는 `~/control_digi.cshrc`를 통해 Cadence 환경을 설정한다. 원본
리포트에는 배정 계정의 홈 경로가 남을 수 있지만 접속 비밀번호는 저장하지 않는다.

## 폴더 구성

- `01_스터디문서`: 검수한 Word 스터디 가이드
- `02_papers`: 공개 원문 PDF 12편과 읽기 순서
- `03_설계준비`: 범위 결정, RTL 사양, 검증·PPA 계획
- `rtl`: V0/V1 중재기, V1 FIFO, 공통 row batcher, V1-row/V2 통합 TX와 RX
- `tb`: self-checking SystemVerilog 테스트벤치
- `scripts`: 로컬 XSim 및 서버 Xcelium·Genus 재현 흐름
- `reports`: 원본 로그·합성 리포트와 해석 문서
- `99_도구`: 논문 재다운로드 스크립트

## 설계 논리축 (7/28 확정, 8/24 구현 경계 반영)

| 단계 | 중재 | 전송 포맷 | 답하는 질문 |
| --- | --- | --- | --- |
| V0 | 고정 우선순위 | flat 주소 | 전통 AER은 왜 무너지는가 |
| V1 | flat 라운드로빈 | flat 주소 | 중재를 고치면 얼마나 나아지는가 |
| V2 | 공통 row 라운드로빈 | word-serial 프레임 | **통신 방식을 바꾸면 얼마나 나아지는가** |

과제가 묻는 것은 중재 개선이 아니라 통신 방식이므로 V2가 본론이다.
프레임 포맷 정의는 `03_설계준비/01_RTL_사양서_초안.md` 4장에 있다.
V1 8월 9일과 V2 8월 16일은 내부 마감선이었고, 실제 제출 기한은 8월 28일이다.
FIFO는 별도 실험축으로 V1-flat에만 추가했다. 현재 제출 증거는 FIFO를 포함한
단일 V1/V2 전체 시스템이 아니라 위 구현 경계를 따른다. 특히
V1-row/V2 프로토콜 비교는 FIFO depth 0이며, depth 1/3/4 FIFO 검증은 flat V1에
한정된다.

## 자료 상태

- Word 가이드: 16쪽 전체 렌더링 확인 완료
- 공개 논문 12편: 열림·페이지 수·첫 페이지 확인 완료
- 미확보 1편: Georgiou & Andreou 2006 (공개 저자본 없음, DOI 안내만 보관)

## 주의

스터디 문서는 설계 방향을 잡는 자료다. 현재 표는 같은 공정·라이브러리·클럭의
Genus 결과지만 활동률은 vectorless이고 모두 pre-layout이다. payload bit 수와
표준셀 PPA를 실제 pad·배선·post-layout 에너지로 확대 해석하지 않는다.
