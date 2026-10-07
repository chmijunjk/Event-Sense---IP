# Vivado 실행 안내

vivado 폴더에는 재현에 필요한 스크립트와 최종 근거 리포트만 보관한다. build_basys3와 build_ad1은 실행할 때 다시 만들어지는 임시 빌드 폴더이므로 평소에는 없다.

## 파일

| 파일 | 용도 |
| --- | --- |
| create_basys3_project_and_bitstream.tcl | 스위치 데모 프로젝트 생성·구현·bitstream 생성 |
| create_ad1_project_and_bitstream.tcl | Pmod AD1 + FSR 프로젝트 생성·구현·bitstream 생성 |
| create_characterization_project_and_bitstream.tcl | 정량 측정용 1 kHz 전 샘플 UART 프로젝트·bitstream 생성 |
| program_characterization.tcl | 정량 측정용 bitstream 보드 프로그램 |
| run_selfcheck_xsim.bat | Python 골든 벡터와 수동 RTL 자동 비교 |
| run_synth.tcl | EventSense 코어만 빠르게 합성 |
| synthesis_reports | 제출 문서에서 인용한 utilization·timing·power 근거 |

실제 보드에서 확인한 bitstream은 빌드 캐시와 분리해 [../bitstreams](../bitstreams/)에 보관한다.

## RTL self-check

EventSense-IP 폴더에서:

    cmd /c vivado\run_selfcheck_xsim.bat

스크립트는 `py -3`, `python` 순서로 Python 3를 찾는다. 별도 실행 파일을 사용하려면 먼저 `EVENTSENSE_PYTHON` 환경 변수에 `python.exe`의 전체 경로를 지정한다.

마지막에 다음 문장이 나와야 한다.

    PASS: EventSense RTL matched Python golden model for 2000 samples

## 스위치 데모 재빌드

    & 'C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat' -mode batch -source vivado\create_basys3_project_and_bitstream.tcl

생성 위치:

    vivado\build_basys3\eventsense_basys3_project\eventsense_basys3.runs\impl_1\eventsense_basys3_top.bit

## Pmod AD1 + FSR 재빌드

    & 'C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat' -mode batch -source vivado\create_ad1_project_and_bitstream.tcl

생성 위치:

    vivado\build_ad1\eventsense_ad1_project\eventsense_ad1.runs\impl_1\eventsense_ad1_top.bit

RTL을 수정해 새 bitstream을 검증했으면 기존 파일을 덮어쓰기 전에 날짜와 보드 시험 결과를 확인한다. 확인이 끝난 결과만 bitstreams 폴더로 복사한다.

## 정량 측정용 재빌드

    & 'C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat' -mode batch -source vivado\create_characterization_project_and_bitstream.tcl

이 빌드는 1 kHz 처리 샘플마다 9바이트 UART 패킷을 보내며, 검증된 결과는 `bitstreams/eventsense_ad1_characterization_top.bit`에 보관한다.

## 빌드 후 정리

- build_basys3와 build_ad1: 필요 없으면 통째로 삭제해도 된다.
- 루트의 vivado.jou, vivado.log, backup 로그: 삭제해도 된다.
- synthesis_reports: 제출 수치의 근거이므로 유지한다.
- bitstreams: 재빌드 없이 보드에 바로 올리는 최종 파일이므로 유지한다.
