NEXUS Digital 2차 과제 최종 제출본
=================================

1. 메일에 직접 첨부할 파일
   - NEXUS_2차_최종발표_10분.pptx
   - NEXUS_2차_상세설계보고서.pdf
   - NEXUS_2차_10분_발표대본.txt

2. 추가 설명자료
   - 01_RTL: DELTA 디코더, 3-Multiplier 좌표 변환기, top RTL
   - 02_기능검증: directed testbench, RTL 로그, VCD
   - 03_합성: Genus netlist/SDF/SDC와 area·timing·power 보고서
   - 04_배치배선: GDS/DEF/SPEF/SDF/post-route netlist와 Innovus 보고서
   - 05_PostSim: post-layout testbench와 SDF 적용 시뮬레이션 로그
   - 06_공식데이터_검증: 공식 데이터 추출 벡터, golden 비교 로그, 시각화
   - 07_설계문서: 설계사양, 검증계획, 결과분석, 제출물목록

3. 최종 수치
   - 동작 주파수: 200 MHz
   - 합성 cell area: 9,716.220 um^2
   - 배치배선 cell area: 9,968.958 um^2
   - post-route total power: 0.870542 mW
   - post-route setup WNS/TNS: +0.056 ns / 0.000 ns
   - post-route hold WNS/TNS: +0.302 ns / 0.000 ns
   - DRC violation: 0
   - connectivity issue: 0
   - 공식 데이터: 4,096 packet words / 3,321 events / 0 mismatch
   - post-layout simulation: PASS

4. 수치 해석 범위
   - PPA는 매퍼 코어 기준이며 pad, package, 외부 SRAM은 제외함
   - 전력은 post-route RC와 vectorless activity 기반 추정값임
   - 라이브러리 조건은 gpdk045 slow 0.9 V, 125 C임

5. 발표 녹화
   - PPT의 각 슬라이드 발표자 노트에 전체 발표 대본이 포함되어 있음
   - 별도 TXT 대본은 약 1,021어절이며 슬라이드 전환을 포함해 약 10분 분량임
   - 제출 전에 발표자 본인 음성으로 PPT 화면 녹화를 추가해야 함

작성 기준: 2026-09-30
