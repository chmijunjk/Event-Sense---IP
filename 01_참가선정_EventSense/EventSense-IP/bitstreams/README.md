# 검증 완료 bitstream

이 폴더의 파일은 Vivado 중간 빌드 폴더에서 분리해 보관한 최종 결과다.

| 파일 | 용도 | 빌드 시각 | SHA-256 |
| --- | --- | --- | --- |
| [eventsense_basys3_top.bit](eventsense_basys3_top.bit) | 스위치 입력 데모 | 2026-07-02 10:33 | 8026ED5C9A10B7226592F45FF27AAA97D2D101AA2A3FFD6A780E11083752FB74 |
| [eventsense_ad1_top.bit](eventsense_ad1_top.bit) | Pmod AD1 + FSR + UART | 2026-07-13 21:16 | E31E95D1BA502A804DE5B2D621C4BB0025FC05831774B55E6B8CF1E243EC3A20 |
| [eventsense_ad1_characterization_top.bit](eventsense_ad1_characterization_top.bit) | 정량 힘 검증용 1 kHz 전 샘플 UART | 2026-07-18 19:44 | FADF96CBD0A81A5ACC819B5807EA05C106D51DA7E55FAE91DE2ECFB282347772 |

보드 업로드와 배선 절차는 [Basys 3 사용법](../report/보드_브링업_체크리스트.md)을 따른다. 소스를 수정하면 [Vivado 실행 안내](../vivado/README.md)의 명령으로 다시 빌드하고, 실제 보드 검증이 끝난 파일만 이 폴더에 교체한다.
