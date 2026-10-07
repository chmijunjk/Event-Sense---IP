# NEXUS 2차 과제: DELTA AER World Mapper

고정된 위치의 960 x 720 DVS가 방향을 바꿀 때 발생하는 DELTA AER 이벤트를
4096 x 2048 world memory 주소로 변환하는 디지털 하드웨어입니다.

## 설계 범위

- 입력: NRV DELTA 32-bit DVS 패킷
- 디코딩: COLUMN, SGROUP, MGROUP, timestamp, frame-end
- 좌표 변환: Q1.14 회전 계수 기반 pixel coordinate to world coordinate
- 처리율: 파이프라인 충전 후 최대 1 event/cycle
- 메모리 인터페이스: 23-bit 선형 주소, polarity, frame number, valid/ready
- world memory: 외부 SRAM 가정. SRAM bit-cell 면적과 전력은 코어 PPA에서 제외

## 폴더

- `rtl`: 합성 가능한 SystemVerilog
- `tb`: 지시형, 실제 데이터, post-layout testbench
- `vectors`: 공식 DELTA 데이터에서 추출한 재현 가능한 입력과 golden output
- `scripts`: Xcelium, Genus, Innovus 실행 파일
- `reports`: 서버 실행 결과
- `docs`: 설계 사양과 결과 분석
- `output`: 최종 보고서와 발표자료

## 서버 재현

```csh
source ~/control_digi.cshrc
csh scripts/run_rtl_xrun.csh
csh scripts/run_real_xrun.csh
csh scripts/run_genus.csh
csh scripts/run_innovus.csh
csh scripts/run_postsim.csh
```

PDK는 프로젝트 아래 `pdk/gsclib045_all_v4.7`에 배치합니다. 공식 원본 데이터는
용량 때문에 제출 패키지에 복제하지 않고, `scripts/generate_real_vectors.py`와
작은 재현용 벡터만 포함합니다.
