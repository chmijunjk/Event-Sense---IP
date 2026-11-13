# 03 월드맵 — 센서 방향 변화에 따른 world map 시연

과제의 핵심인 “센서가 방향을 바꿀 때 출력이 world memory에 정렬된다”를 공식 DELTA 데이터와 실제 RTL로 보여주기 위한 작업 폴더입니다. 팀원 RTL(`../01_팀원초안/rtl`)은 수정하지 않고 그대로 실행합니다.

**현재 상태 (2026-10-07):** 공식 녹화 3개 전체(이벤트 2억 5,019만 개)를 방향 추정 → RTL 레지스터 값 → 팀원 RTL 실행까지 처리했습니다. RTL 출력은 세 녹화 모두 파이썬 모델과 비트 단위로 일치했습니다. 롤 녹화 두 개에서는 현재 RTL로 world map이 만들어집니다. 좌우로 움직이는 09-15에서는 3축 회전 모델로 바꿔도 결과가 나아지지 않았습니다. 따라서 **공식 데이터 기준으로는 현재 2D 회전 모델로 충분**합니다.

## 공식 데이터 결과

| 녹화 | 움직임 | 추정 결과 | 구간-지도 상관 (보정 / 무보정) | RTL 출력 (모델과 비트 일치) | 연속 입력 처리율 @200 MHz |
|---|---|---|---|---:|---:|
| 09-15 14:27:41 | 좌우 이동 | world 중심 X0가 1,735 px 이동, θ −2.6~0.2° | 0.74 / 0.28 | 86,778,745 | 152.39 MEvents/s |
| 09-22 16:42:32 | 롤 | θ 0 → −323.6°, 최고 521°/s | 0.56 / 0.12 | 75,340,609 | 150.39 MEvents/s |
| 09-22 16:42:44 | 롤(반대 방향) | θ 0 → +374.3°, 최고 619°/s | 0.61 / 0.13 | 88,075,183 | 151.99 MEvents/s |

- RTL은 각 녹화를 stall 없이 한 번, 10% 무작위 stall로 한 번 실행했습니다. 두 출력의 해시가 같고 모델과도 같습니다. RTL이 쓴 메모리 요청으로 그린 world map도 모델 이미지와 픽셀 단위로 같습니다.
- 처리율은 재검토의 계산식 `200 MHz × E/(P+E)`과 소수 둘째 자리까지 같습니다. 파일 평균 입력률 47~55 MEvents/s 대비 약 2.8배 여유입니다. 기존 보고서의 3.6배는 매퍼 단독 상한(200 MEvents/s) 기준입니다.
- format error 7건은 각 파일 앞의 header word입니다. 첫 COLUMN 이전 그룹 이벤트(3/1/0개)는 RTL reset 문맥(x=0)으로 처리됐습니다.
- 롤은 최고 0.48°/프레임으로 빨라서 센서 모서리가 프레임당 약 5 px 움직입니다. 방향값은 프레임마다(약 1.3 kHz) 바꿔야 하며, 현재 RTL에는 이를 보장할 프레임 동기 갱신 블록이 없습니다.

![09-22 16:42:32 롤: 보정 없음 vs 현재 RTL world map](results/2026-09-22-16-42-32-DELTA/2026-09-22-16-42-32-DELTA_raw_vs_world.jpg)

![09-22 16:42:44 롤(반대 방향): 보정 없음 vs 현재 RTL world map](results/2026-09-22-16-42-44-DELTA/2026-09-22-16-42-44-DELTA_raw_vs_world.jpg)

![09-15 좌우 이동: 보정 없음 vs 현재 RTL world map](results/2026-09-15-14-27-41-DELTA/2026-09-15-14-27-41-DELTA_raw_vs_world.jpg)

녹화별 폴더에는 다음이 있습니다.
- world map 원본 크기 이미지와 회전 궤적 그림
- RTL 실행 로그와 요약 JSON
- **프레임별 방향값 CSV**(`*_cfg.csv`). `cos_q14`, `sin_q14`, `world_cx`, `world_cy`는 RTL의 cfg 포트에 그대로 넣는 값입니다. 대회 서버의 Xcelium에서도 같은 입력으로 재현할 수 있습니다(아래 “서버 재현”).

### 09-15: 3축 회전 모델로 바꾸면 나아지나

합성 데이터에서는 화각 60° 카메라가 yaw 30°를 돌면 현재 2D 모델이 주변부를 크게 번지게 했습니다. 그래서 09-15에도 회전 모델(원통 world, 3축 회전 추적, 초점거리 탐색)을 적용해 봤습니다.

| 초점거리 f [px] | 500 | 800 | 1,000 | 1,600 | 2,400 | 3,600 | 6,000 | 12,000 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 구간-지도 상관(중앙값) | 0.44 | 0.56 | 0.62 | 0.70 | 0.73 | 0.74 | 0.74 | 0.74 |

- 상관이 원근이 없는 극한(f → ∞, 2D 이동과 같음)까지 계속 올라갑니다. 최적값 12,600 px는 화각 4.4°에 해당합니다. 테이블 구멍 간격이 화면 위로 갈수록 크게 줄어드는 장면과 맞지 않으므로, 실제 렌즈 값이 아니라 “광학 중심 회전의 원근 흔적이 없다”는 뜻입니다.
- 최적 f로 만든 회전 모델 world map은 현재 2D RTL 모델의 결과와 사실상 같습니다(아래 그림).
- 띠별 이동량을 위상 상관으로 측정했습니다(8프레임 간격, 150쌍).
  - 왼쪽·가운데·오른쪽 띠는 0.990 : 1.004 : 0.990으로 균일합니다. 화각 50° 렌즈로 좌우 회전했다면 가장자리가 약 10% 더 움직여야 합니다.
  - 위·가운데 띠도 0.995 : 1.001로 같습니다.
  - 가까운 테이블 면이 있는 아래 띠만 0과 1 사이로 갈려 따로 움직입니다.
- 해석: 09-15는 광학 중심에서 도는 회전이라기보다, 카메라 이동이나 광학 중심에서 벗어난 축의 회전이 섞인 촬영으로 보입니다. 남은 번짐은 회전 모델로 바꿔도 줄지 않습니다. 촬영 방식과 렌즈 화각은 주최측에 확인할 가치가 있습니다.

![09-15: 현재 2D RTL 모델 vs 3축 회전 모델](results/2026-09-15-14-27-41-DELTA/2026-09-15-14-27-41-DELTA_2d_vs_rotation_model.jpg)

세부 수치는 `results/2026-09-15-14-27-41-DELTA/*_rotation_model_check.json`에 있습니다.

## 배경

- 기존 실데이터 검증은 09-15 파일 첫 4,096 word(frame 68~71, 이벤트 3,321개)를 0°로만 비교했습니다. 센서가 움직이는 구간이 없습니다.
- DELTA 데이터에는 IMU 정보가 없어서 `cfg_cos_q14`·`cfg_sin_q14`·`cfg_world_cx/cy`에 넣을 방향값의 출처가 정의돼 있지 않습니다.
- 현재 RTL은 2D 회전 + world 중심 이동 모델입니다. 롤에는 정확하지만, 넓은 화각 카메라의 큰 좌우·상하 회전은 원근 때문에 맞지 않습니다(합성 yaw 그림 참고).

## 방법

1. **디코딩** `delta_stream.py`: 팀원 디코더와 같은 비트필드 해석으로 RTL과 같은 순서의 이벤트를 만듭니다. 첫 COLUMN 이전 그룹은 RTL reset 문맥(column 0, frame 0)을 그대로 따릅니다.
2. **방향 추정** `tracker.py`: 4프레임 구간의 이벤트 이미지를 지금까지 만든 지도에 ECC로 정렬해 `(theta, X0, Y0)`를 구합니다. 활동이 줄어들면 구간을 최대 16프레임까지 늘립니다. IMU·짐벌 엔코더 대신 쓰는 오프라인 추정입니다.
3. **레지스터 값** `mapper_model.py`: 프레임별 자세를 `cos/sin` Q1.14와 정수 world 중심으로 양자화해 CSV로 저장합니다. 매퍼 모델은 RTL과 비트 단위로 같습니다.
4. **world map** `worldmap.py`: 모든 이벤트를 비트 정확 모델로 변환해 4096×2048 world memory에 ON/OFF로 누적하고, 보정 없는 센서 좌표 누적과 비교합니다.
5. **RTL 실행** `run_rtl.py` + `sim/world_mapper_harness.cpp`: Verilator로 팀원 RTL을 실행합니다.
   - 패킷을 쉬지 않고 연속으로 넣고, 받아들인 COLUMN의 프레임 번호에 맞춰 cfg를 바꿉니다.
   - 선택적으로 `mem_ready`를 무작위로 멈춥니다.
   - 출력 전체를 파이썬 모델과 비트 단위로 비교하고 처리 사이클을 셉니다.
   - `render_rtl_map.py`는 RTL이 쓴 메모리 요청으로 world map을 그립니다.
6. **서버용 테스트벤치** `sim/tb_world_mapper_stream.sv`: 같은 검증을 SystemVerilog로 옮겼습니다.
   - 원본 `.dvs`를 `$fread`로 읽고, 프레임별 cfg 표를 적용하며, 출력 전체를 파일로 남깁니다.
   - 입력은 하강 에지에 바꾸고 핸드셰이크는 상승 에지 전에 판정하므로, post-route 넷리스트와 SDF에도 그대로 쓸 수 있습니다.
   - `compare_stream_out.py`가 입력 준비와 결과 비교를 맡습니다.
7. **회전 모델 시제품** `projective.py`: 픽셀 광선 `(u, v, f)`를 3축 회전 `R`로 돌려 world 면에 투영합니다.
   - 평면(`K R K⁻¹`, homography)과 원통(좌우 회전이 순수한 가로 이동이 됨) 두 가지를 지원합니다.
   - 구간마다 회전 증분 3개를 직접 최적화하고, 초점거리는 데이터에서 찾습니다.
   - 하드웨어가 아닌 부동소수점 시제품이며, 2D 유지와 회전 모델 확장 사이의 결정 근거용입니다.
   - 순수 롤에서는 초점거리를 관측할 수 없으므로 좌우·상하 움직임이 있는 녹화에만 씁니다.
8. **시차 판별** `parallax_check.py`: 띠별 가로 이동량을 비교해 순수 회전인지, 카메라 이동이 섞였는지 판별합니다.

> 프레임 단위 cfg 갱신은 하네스와 테스트벤치가 해 줍니다. RTL에는 아직 프레임 동기 갱신 블록이 없습니다. 이 방식은 이벤트가 매퍼에 들어가는 사이클에는 패킷을 받지 않는다는 RTL 성질에 기대므로 정확합니다. 다만 실제 칩에서는 같은 기능을 RTL에 넣어야 합니다.

## 합성 데이터 검증

| 항목 | 결과 |
|---|---|
| 팀원 테스트벤치(Icarus 12.0) | 지시형 `packets=8 decoded=4 mapped=3 dropped=1`, 실데이터 `packets=4096 events=3321 errors=0` — Xcelium 기록과 동일 |
| 디코더·매퍼 모델 vs 팀원 golden | 3,321개 정확히 일치 |
| RTL(Verilator) vs 모델, 공식 벡터 | 3,321개 비트 일치, 30% 무작위 stall에서도 일치 |
| RTL vs 모델, 합성 롤 0→40° (599프레임 cfg 변경) | 6,532,433개 비트 일치, stall 0/10/20%에서 모두 일치 |
| 서버용 SV 테스트벤치(Icarus) | 공식 벡터 20% stall 3,321개, 합성 롤 130프레임 cfg 변경 + 10% stall 777,395개 비트 일치 |
| 합성 롤 추적 정확도 | 회전 오차 RMS 0.027°, 센서 모서리 오차 RMS 0.58 px(최대 1.7 px, 정수 레지스터 양자화 포함) |
| 합성 2D 이동 추적 | 모서리 오차 RMS 1.8 px. 카메라가 멈추는 마지막 구간에서만 최대 7 px |
| 구간-지도 상관(보정 / 무보정) | 롤 0.90 / 0.20, 2D 이동 0.83 / 0.03 |
| 원근 yaw 30°(화각 60°) | 현재 2D 모델 0.45로 주변부가 번짐. 회전 모델 0.87~0.90, yaw 0→29.96°(정답 30°) |
| 초점거리 탐색 | 상관 최대가 정답 831 px에서 나옴(500→0.39, 750→0.79, **831→0.87**, 900→0.84, 1200→0.62) |

![합성 롤: 보정 없음 vs RTL 모델 world map](results/synthetic/synth_roll_raw_vs_world.jpg)

![원근 yaw: 현재 2D 모델 vs 회전 모델 시제품](results/synthetic/synth_yaw_2d_vs_projective.jpg)

## 실행

필요한 것: Python 3, NumPy, SciPy, OpenCV(`opencv-python-headless`), Pillow, Matplotlib, Verilator 5.x. 팀원 테스트벤치와 SV 테스트벤치 재현에는 Icarus Verilog를 씁니다. 녹화 한 개를 처리할 때 메모리를 최대 약 8 GB 쓰므로 녹화는 하나씩 돌립니다.

```bash
cd scripts
python3 check_vector.py                          # 모델 vs 팀원 golden
python3 run_rtl.py ../../01_팀원초안/vectors/delta_packets.hex --stall 0.3
SKIP_PROJECTIVE=1 ./run_all.sh ../results <녹화.zip>        # 추적 → world map → RTL 비교
PROJECTIVE_ARGS="--search-start 700" ./run_all.sh ../results 2026-09-15-14-27-41-DELTA.zip

# 합성 검증
python3 synth.py roll --out /tmp/synth_roll.dvs
python3 worldmap.py /tmp/synth_roll.dvs --out-dir /tmp/res
python3 check_synth.py /tmp/res/synth_roll/synth_roll_cfg.csv /tmp/synth_roll.truth.csv
```

`build/`(Verilator 산출물)와 `work/`(임시 스트림·RTL 출력)는 Git에서 제외됩니다.

### 서버 재현 (Xcelium)

```csh
# 입력 준비: 원본 스트림과 cfg 표(64-bit hex)를 만들고 plusarg를 출력
python3 scripts/compare_stream_out.py prepare 2026-09-22-16-42-32-DELTA.zip \
    --cfg results/2026-09-22-16-42-32-DELTA/2026-09-22-16-42-32-DELTA_cfg.csv --workdir stream_tb
# RTL
xrun -64bit -sv ../01_팀원초안/rtl/*.sv sim/tb_world_mapper_stream.sv <위에서 출력된 plusarg> +STALL=10
# post-route: rtl 대신 셀 모델 + postroute.v + SDF(MTM MAXIMUM)를 같은 TB에 연결
python3 scripts/compare_stream_out.py compare 2026-09-22-16-42-32-DELTA.zip stream_tb/2026-09-22-16-42-32-DELTA.out.hex \
    --cfg results/2026-09-22-16-42-32-DELTA/2026-09-22-16-42-32-DELTA_cfg.csv
```

## 데이터

공식 녹화 3개는 데이터 전용 브랜치 `data/delta-raw`에 Git LFS로 있습니다. main에는 포함되지 않습니다. 받는 방법은 그 브랜치의 README를 따릅니다. 이미 클론한 저장소에서는 다음처럼 받을 수 있습니다.

```bash
git fetch origin data/delta-raw
git lfs fetch origin refs/remotes/origin/data/delta-raw   # .git/lfs/objects에 저장
```

## 한계와 다음 단계

- DELTA 비트필드 해석은 팀원 RTL과 같습니다. SDK 출력(DVS Viewer HDF5 export)과의 독립 대조는 아직 하지 않았습니다.
- 방향값은 데이터에서 추정한 값입니다. 실제 시스템에서는 IMU·짐벌 등 방향 공급원과 이벤트 프레임의 동기화를 사양에 정의해야 합니다.
- 다음 단계는 다음과 같습니다.
  - 프레임 동기 cfg 갱신 블록을 RTL에 추가합니다 → `../04_RTL보완`에서 완료(프레임 동기판과 면적 축소판, `run_rtl.py --design frame_sync | frame_sync_area`).
  - 대회 서버에서 SV 테스트벤치로 RTL과 post-route 넷리스트를 공식 녹화에 돌립니다. post-route는 SDF `MAXIMUM`과 RECREM 분리를 함께 적용합니다 → 실행 묶음 `../04_RTL보완/server` 준비 완료, 서버 실행 대기.
  - 09-15 촬영 방식(회전축, 렌즈 화각)을 주최측에 확인합니다.
  - 넓은 화각의 큰 좌우 회전 대응(원통·투영 모델)은 합성 결과와 함께 확장 방향으로 정리합니다.
