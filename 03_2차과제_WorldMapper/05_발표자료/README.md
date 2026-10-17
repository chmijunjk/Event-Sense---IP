# 05 발표자료 — 2차 결과 발표 PPT

제출 기준(20쪽 이내, 10분 영상)에 맞춘 발표자료입니다. 슬라이드는 18장이고, 각 슬라이드의 발표자 노트가 영상 대본입니다(노트 기준 약 9분 10초).

- `NEXUS_2차_발표.pptx`: 발표자료
- `NEXUS_2차_발표대본.md`: 노트를 옮긴 녹화용 대본(`extract_script.py`로 생성)
- `build_deck.js`: 생성 스크립트. 수치를 고치면 다시 만듭니다.
- `img/`: 슬라이드 그림. `../03_월드맵/results`에서 가져와 자르거나 색만 바꿨습니다.
- `theta_series.json`: 3쪽 회전각 차트 데이터(`../03_월드맵/results/*/*_cfg.csv`에서 26프레임 간격으로 추출)

## 구성

| 쪽 | 내용 | 근거 |
|---:|---|---|
| 1 | 표지 | 09-22 16:42:44 world map |
| 2 | 과제와 목표 | 과제 사양 |
| 3 | 공식 데이터 분석: 1.3 kHz, 최고 619°/s | `03_월드맵` 결과, 프레임별 부하 측정 |
| 4 | 시스템 구조 | `04_RTL보완/rtl` |
| 5 | 디코더 포함 처리율 150 MEvents/s | RTL 전체 실행 사이클 |
| 6 | 3곱셈 회전 데이터패스 | `world_coord_mapper_3mul.sv`, 비트 모델 |
| 7 | 방향값 추정 | `tracker.py`, 합성 검증 |
| 8–9 | world map 결과(롤 2개, 좌우 이동 1개) | `03_월드맵/results` |
| 10 | 2D 모델로 충분한가 | 합성 yaw, 09-15 초점거리 탐색, 띠별 이동 |
| 11–12 | 초안의 한계와 프레임 동기 블록 | `04_RTL보완/README.md` |
| 13 | 검증: 비트 일치, 결함 주입, 스트레스 | 같은 README |
| 14 | 면적 되찾기: 매퍼가 빌 때만 프레임 교체 | `04_RTL보완/rtl_area` |
| 15 | 면적·타이밍·전력 | 초안 Genus·Innovus 보고서, `yosys_area.py` |
| 16 | post-sim 보완 | 초안 `reports/postsim/xrun.log`, `04_RTL보완/server` |
| 17 | 장단점과 고려 사항 | — |
| 18 | 정리와 다음 단계 | — |

## 다시 만들기

```bash
npm install pptxgenjs@3.12.0
node build_deck.js NEXUS_2차_발표.pptx [pptx 스킬의 scripts/apply_theme.js]
python3 extract_script.py NEXUS_2차_발표.pptx NEXUS_2차_발표대본.md   # python-pptx 필요
```

`apply_theme.js`를 주면 테마 색이 덱에 기록됩니다. 글꼴은 맑은 고딕입니다.

## 서버 결과가 나오면 고칠 곳

- 15쪽: 면적 축소판의 Genus·Innovus 면적, 타이밍(setup·fast 코너 hold), 전력. 현재는 Yosys 추정치입니다.
- 16쪽: 게이트 레벨 post-sim 결과(타이밍 체크 적용률, 비트 일치, 위반 수).
- 18쪽: 다음 단계 문구.
