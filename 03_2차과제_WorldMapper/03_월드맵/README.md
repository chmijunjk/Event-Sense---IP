# 03 월드맵 — 센서 방향 변화에 따른 world map 시연

과제의 핵심인 “센서가 방향을 바꿀 때 출력이 world memory에 정렬된다”를 공식 DELTA 데이터와 실제 RTL로 보여주기 위한 작업 폴더입니다. 팀원 RTL(`../01_팀원초안/rtl`)은 수정하지 않고 그대로 실행합니다.

**현재 상태 (2026-10-07):** 파이프라인과 검증 도구는 완성했고, 정답을 아는 합성 데이터와 공식 벡터로 검증했습니다. 공식 녹화 3개는 비공개 릴리스에만 있어 아직 실행하지 못했습니다. 데이터가 올라오면 `scripts/run_all.sh`로 바로 실행합니다(아래 “데이터 준비”).

## 왜 필요한가

- 기존 실데이터 검증은 09-15 파일 첫 4,096 word(frame 68~71, 이벤트 3,321개)를 0°로만 비교했습니다. 센서가 움직이는 구간이 없습니다.
- DELTA 데이터에는 IMU 정보가 없어서 `cfg_cos_q14`·`cfg_sin_q14`·`cfg_world_cx/cy`에 넣을 방향값의 출처가 정의돼 있지 않습니다.
- 공식 데이터 중 09-15는 좌우 회전(팬), 09-22 두 개는 롤로 보입니다(팀원 보고서 4쪽). 현재 2D 회전 모델은 롤에는 정확하지만 원근이 있는 좌우 회전에는 맞지 않습니다.

## 방법

1. **디코딩** `delta_stream.py`: 팀원 디코더와 같은 비트필드 해석으로 RTL과 같은 순서의 이벤트를 만듭니다. 첫 COLUMN 이전 그룹은 RTL reset 문맥(column 0, frame 0)을 그대로 따릅니다.
2. **방향 추정** `tracker.py`: 4프레임 구간의 이벤트 이미지를 지금까지 만든 지도에 ECC로 정렬해 `(theta, X0, Y0)`를 구합니다. 활동이 줄어들면 구간을 최대 16프레임까지 늘립니다. IMU·짐벌 엔코더 대신 쓰는 오프라인 추정입니다.
3. **레지스터 값** `mapper_model.py`: 프레임별 자세를 `cos/sin` Q1.14와 정수 world 중심으로 양자화해 CSV로 저장합니다. 매퍼 모델은 RTL과 비트 단위로 같습니다.
4. **world map** `worldmap.py`: 모든 이벤트를 비트 정확 모델로 변환해 4096×2048 world memory에 ON/OFF로 누적하고, 보정 없는 센서 좌표 누적과 비교합니다.
5. **RTL 실행** `run_rtl.py` + `sim/world_mapper_harness.cpp`: Verilator로 팀원 RTL을 실행합니다. 패킷을 쉬지 않고 연속으로 넣고, 받아들인 COLUMN의 프레임 번호에 맞춰 cfg를 바꾸며, 선택적으로 `mem_ready`를 무작위로 멈춥니다. 출력 전체를 파이썬 모델과 비트 단위로 비교하고 처리 사이클을 셉니다.
6. **투영 모델 시제품** `projective.py`: `[X,Y,1] ~ K R K⁻¹ [u,v,1]`로 3축 회전을 추적하고 초점거리를 데이터에서 찾습니다. 하드웨어가 아닌 부동소수점 시제품이며, 2D 유지와 homography 확장 사이의 결정 근거용입니다.

> 프레임 단위 cfg 갱신은 하네스가 해 줍니다. RTL에는 아직 프레임 동기 갱신 블록이 없습니다. 하네스 방식은 이벤트가 매퍼에 들어가는 사이클에는 패킷을 받지 않는다는 RTL 성질에 기대므로 정확하지만, 실제 칩에서는 같은 기능을 RTL에 넣어야 합니다.

## 지금까지의 검증 결과

| 항목 | 결과 |
|---|---|
| 팀원 테스트벤치(Icarus 12.0) | 지시형 `packets=8 decoded=4 mapped=3 dropped=1`, 실데이터 `packets=4096 events=3321 errors=0` — Xcelium 기록과 동일 |
| 디코더·매퍼 모델 vs 팀원 golden | 3,321개 정확히 일치 |
| RTL(Verilator) vs 모델, 공식 벡터 | 3,321개 비트 일치, 30% 무작위 stall에서도 일치 |
| RTL vs 모델, 합성 롤 0→40° (599프레임 cfg 변경) | 6,532,433개 비트 일치, stall 0/10/20%에서 모두 일치 |
| 연속 입력 처리율 | 사이클 = 패킷 수 + 이벤트 수 + 3. 공식 벡터 89.5, 합성 롤 121.7 MEvents/s @200 MHz |
| 합성 롤 추적 정확도 | 회전 오차 RMS 0.027°, 센서 모서리 오차 RMS 0.58 px(최대 1.7 px, 정수 레지스터 양자화 포함) |
| 합성 2D 이동 추적 | 모서리 오차 RMS 1.8 px. 카메라가 멈추는 마지막 구간에서만 최대 7 px |
| 구간-지도 상관(보정 / 무보정) | 롤 0.90 / 0.20, 2D 이동 0.83 / 0.03 |
| 원근 yaw 30°(화각 60°) | 현재 2D 모델 0.45로 주변부가 번짐. 투영 시제품 0.87, yaw 0→30.15°(정답 30°) |
| 초점거리 탐색 | 상관 최대가 정답 831 px에서 나옴(500→0.39, 750→0.79, **831→0.87**, 900→0.84, 1200→0.62) |

![합성 롤: 보정 없음 vs RTL 모델 world map](results/synthetic/synth_roll_raw_vs_world.jpg)

![원근 yaw: 현재 2D 모델 vs 투영 시제품](results/synthetic/synth_yaw_2d_vs_projective.jpg)

## 실행

필요한 것: Python 3, NumPy, SciPy, OpenCV(`opencv-python-headless`), Pillow, Matplotlib, Verilator 5.x. 팀원 테스트벤치 재현에는 Icarus Verilog를 씁니다.

```bash
cd scripts
python3 check_vector.py                          # 모델 vs 팀원 golden
python3 run_rtl.py ../../01_팀원초안/vectors/delta_packets.hex --stall 0.3
./run_all.sh ../results <녹화.zip> [...]          # 추적 → world map → RTL 비교 → 투영 시제품
SKIP_PROJECTIVE=1 ./run_all.sh ../results <녹화.zip>   # 투영 시제품 생략

# 합성 검증
python3 synth.py roll --out /tmp/synth_roll.dvs
python3 worldmap.py /tmp/synth_roll.dvs --out-dir /tmp/res
python3 check_synth.py /tmp/res/synth_roll/synth_roll_cfg.csv /tmp/synth_roll.truth.csv
```

`build/`(Verilator 산출물)와 `work/`(임시 스트림·RTL 출력)는 Git에서 제외됩니다.

## 데이터 준비

공식 녹화는 저장소 릴리스 첨부파일에만 있습니다. 작업 환경에서 받을 수 있도록 데이터 전용 브랜치 `data/delta-raw`에 Git LFS로 올립니다. main에는 영향이 없습니다.

```powershell
# digital.zip 안의 digital\2026-09-*-DELTA.zip 3개를 한 폴더에 꺼낸 뒤
mkdir delta-upload; cd delta-upload
git init -b data/delta-raw
git lfs install
git lfs track "*.zip"
copy <꺼낸폴더>\2026-09-*-DELTA.zip .
git add .gitattributes *.zip
git commit -m "Add official DELTA recordings via LFS"
git remote add origin https://github.com/chmijunjk/Event-Sense---IP.git
git push -u origin data/delta-raw
```

## 한계와 다음 단계

- DELTA 비트필드 해석은 팀원 RTL과 같습니다. SDK 출력(DVS Viewer HDF5 export)과의 독립 대조는 아직 하지 않았습니다.
- 방향값은 데이터에서 추정한 값입니다. 실제 시스템에서는 IMU·짐벌 등 방향 공급원과 이벤트 프레임의 동기화를 사양에 정의해야 합니다.
- 다음 단계는 다음과 같습니다.
  - 공식 3개 녹화를 실행하고 RTL world map 이미지를 확보합니다.
  - 09-15(좌우 회전)에서 2D 모델과 투영 시제품을 비교해 RTL 확장 여부를 결정합니다.
  - 프레임 동기 cfg 갱신 블록을 RTL에 추가합니다.
