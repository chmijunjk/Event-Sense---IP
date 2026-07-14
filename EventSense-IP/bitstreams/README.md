# 검증 완료 bitstream

이 폴더의 두 파일은 Vivado 중간 빌드 폴더에서 분리해 보관한 최종 결과다.

| 파일 | 용도 | 빌드 시각 | SHA-256 |
| --- | --- | --- | --- |
| [eventsense_basys3_top.bit](eventsense_basys3_top.bit) | 스위치 입력 데모 | 2026-07-02 10:33 | 8026ED5C9A10B7226592F45FF27AAA97D2D101AA2A3FFD6A780E11083752FB74 |
| [eventsense_ad1_top.bit](eventsense_ad1_top.bit) | Pmod AD1 + FSR + UART | 2026-07-13 21:16 | E31E95D1BA502A804DE5B2D621C4BB0025FC05831774B55E6B8CF1E243EC3A20 |

보드 업로드와 배선 절차는 [Basys 3 사용법](../report/보드_브링업_체크리스트.md)을 따른다. 소스를 수정하면 [Vivado 실행 안내](../vivado/README.md)의 명령으로 다시 빌드하고, 실제 보드 검증이 끝난 파일만 이 폴더에 교체한다.
