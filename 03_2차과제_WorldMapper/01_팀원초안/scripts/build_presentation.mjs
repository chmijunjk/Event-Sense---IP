import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { FileBlob, Presentation, PresentationFile } from "@oai/artifact-tool";

const projectDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const skillDir = "C:/Users/super/.codex/plugins/cache/openai-primary-runtime/presentations/26.905.11957/skills/presentations";
const runtimePython = "C:/Users/super/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe";
const { resolvePresentationFont, applyPresentationChartFont, finalizePresentation } = await import(
  pathToFileURL(path.join(skillDir, "container_tools/artifact_tool_utils.mjs")).href,
);

const FONT = resolvePresentationFont({ fontFamily: "Malgun Gothic" });
const MONO = FONT;
const W = 1280;
const H = 720;
const C = {
  bg: "#06111F",
  panel: "#0B1E2D",
  panel2: "#102A3D",
  white: "#F6FBFF",
  ink: "#CFE0ED",
  muted: "#8EA5B8",
  grid: "#18354A",
  teal: "#00C49A",
  cyan: "#35B7FF",
  magenta: "#FF4F9A",
  yellow: "#FFD166",
  green: "#78E08F",
};

const presentation = Presentation.create({ slideSize: { width: W, height: H } });
const speakerScript = new Map();
presentation.theme.colorScheme = {
  name: "NEXUS Circuit Map",
  themeColors: {
    accent1: C.teal, accent2: C.cyan, accent3: C.magenta, accent4: C.yellow,
    accent5: C.green, accent6: "#7F7EFF", bg1: C.bg, bg2: C.panel,
    tx1: C.white, tx2: C.ink, dk1: "#000000", dk2: C.bg,
    lt1: C.white, lt2: C.ink, hlink: C.cyan, folHlink: C.magenta,
  },
};

function addShape(slide, geometry, x, y, w, h, fill = "none", lineFill = "none", lineWidth = 0, radius) {
  return slide.shapes.add({
    geometry,
    position: { left: x, top: y, width: w, height: h },
    fill,
    line: { style: "solid", fill: lineFill, width: lineWidth },
    ...(radius ? { borderRadius: radius } : {}),
  });
}

function addText(slide, text, x, y, w, h, size = 22, color = C.white, bold = false, align = "left", family = FONT) {
  const box = addShape(slide, "textbox", x, y, w, h, "none", "none", 0);
  box.text = text;
  box.text.style = {
    typeface: family,
    fontSize: size,
    color,
    bold,
    alignment: align,
    verticalAlignment: "middle",
    autoFit: "shrinkText",
  };
  return box;
}

function addLine(slide, x, y, w, h, color = C.grid, width = 2) {
  return addShape(slide, "line", x, y, w, h, "none", color, width);
}

function addArrow(slide, x, y, w = 48, h = 18, color = C.teal) {
  return addShape(slide, "rightArrow", x, y, w, h, color, "none", 0);
}

function addPill(slide, text, x, y, w, color = C.teal) {
  const p = addShape(slide, "roundRect", x, y, w, 32, "none", color, 1.4, "rounded-full");
  p.text = text;
  p.text.style = { typeface: FONT, fontSize: 12, bold: true, color, alignment: "center", verticalAlignment: "middle", autoFit: "shrinkText" };
  return p;
}

function addMetric(slide, value, label, x, y, w, accent = C.teal, size = 34) {
  addLine(slide, x, y, w, 0, accent, 3);
  addText(slide, value, x, y + 10, w, 54, size, C.white, true);
  addText(slide, label, x, y + 61, w, 28, 14, C.muted, false);
}

function addNode(slide, label, x, y, w, h, accent = C.cyan, sub = "") {
  const n = addShape(slide, "roundRect", x, y, w, h, C.panel, accent, 1.5, "rounded-xl");
  n.text = sub ? `${label}\n${sub}` : label;
  n.text.style = { typeface: FONT, fontSize: sub ? 18 : 20, bold: true, color: C.white, alignment: "center", verticalAlignment: "middle", autoFit: "shrinkText" };
  return n;
}

function baseSlide(title, section, number) {
  const s = presentation.slides.add();
  s.background.fill = C.bg;
  addLine(s, 58, 29, 1164, 0, C.grid, 1);
  addText(s, section, 62, 35, 310, 22, 12, C.teal, true);
  addText(s, String(number).padStart(2, "0"), 1160, 34, 60, 22, 12, C.muted, true, "right", MONO);
  addText(s, title, 62, 63, 1080, 58, 38, C.white, true);
  return s;
}

function note(slide, body, sources) {
  const full = `${body}\n\n출처: ${sources}`;
  slide.speakerNotes.textFrame.setText(full);
  speakerScript.set(slide, full);
}

async function addImage(slide, file, x, y, w, h, alt, fit = "contain") {
  const bytes = new Uint8Array(await fs.readFile(file));
  return slide.images.add({ blob: bytes, contentType: "image/png", alt, fit, position: { left: x, top: y, width: w, height: h } });
}

const assets = path.join(projectDir, "assets");
const layoutPng = path.join(assets, "layout_def.png");
const datasetMontage = path.join(assets, "dataset_0915_montage.png");
const datasetComparison = path.join(assets, "dataset_comparison.png");

const notes = [];

// 1. Cover
{
  const s = presentation.slides.add();
  s.background.fill = C.bg;
  await addImage(s, layoutPng, 650, 0, 630, 720, "Actual post-route DEF visualization", "cover");
  addShape(s, "rect", 0, 0, 730, 720, C.bg, "none", 0);
  addShape(s, "rect", 630, 0, 120, 720, C.bg, "none", 0);
  addLine(s, 86, 148, 0, 420, C.teal, 6);
  addPill(s, "DIGITAL 2차 최종 설계", 116, 112, 198, C.teal);
  addText(s, "DELTA AER\nWorld Mapper", 116, 173, 500, 150, 48, C.white, true);
  addText(s, "960 × 720 pixel coordinate\n→ 4096 × 2048 world memory", 118, 342, 420, 78, 22, C.ink, false);
  addText(s, "RTL · Synthesis · Place & Route · Post-Sim", 118, 458, 470, 36, 15, C.cyan, true);
  addText(s, "NEXUS  |  AI 반도체 회로 설계 경진대회", 118, 590, 470, 28, 14, C.muted, true);
  addText(s, "2026-09-30 설계 기준", 118, 621, 300, 24, 13, C.muted);
  note(s,
    "안녕하세요. NEXUS 팀의 2차 설계 결과를 발표하겠습니다. 이번 설계의 목표는 960 곱하기 720 해상도의 시각 뉴런 이벤트를, 센서 위치는 고정한 채 방향 변화만 반영하여 4096 곱하기 2048 월드 메모리 주소로 변환하는 것입니다. 공식 DELTA 패킷을 직접 해석하는 RTL부터 합성, 배치배선, 포스트 레이아웃 시뮬레이션까지 전체 디지털 구현 흐름을 완료했습니다. 발표에서는 데이터 형식, 좌표 변환 구조, 기능 검증, 그리고 실제 면적·타이밍·전력 결과 순서로 설명드리겠습니다.",
    "주최 측 오리엔테이션 PDF; Innovus final DEF" );
  notes.push(["NEXUS World Mapper", s]);
}

// 2. Definition
{
  const s = baseSlide("과제 정의", "SCOPE", 2);
  addPill(s, "n × m  ≪  N × M", 62, 135, 190, C.yellow);
  addText(s, "960 × 720", 72, 203, 260, 54, 34, C.white, true);
  addText(s, "시각 뉴런 좌표", 72, 254, 260, 32, 17, C.muted);
  addArrow(s, 347, 224, 96, 26, C.teal);
  addText(s, "고정 위치\n방향 변경", 360, 264, 120, 50, 15, C.teal, true, "center");
  addText(s, "4096 × 2048", 502, 203, 300, 54, 34, C.white, true);
  addText(s, "world memory", 502, 254, 260, 32, 17, C.muted);
  addShape(s, "roundRect", 835, 142, 365, 390, C.panel, C.grid, 1, "rounded-2xl");
  const reqs = [
    ["01", "입력", "NRV DELTA 32-bit 패킷", C.cyan],
    ["02", "변환", "Q1.14 2D rotation", C.teal],
    ["03", "출력", "23-bit world address", C.magenta],
    ["04", "저장", "외부 SRAM update interface", C.yellow],
  ];
  reqs.forEach((r, i) => {
    const y = 170 + i * 82;
    addText(s, r[0], 858, y, 42, 25, 13, r[3], true, "center", MONO);
    addText(s, r[1], 915, y - 3, 80, 28, 17, C.white, true);
    addText(s, r[2], 915, y + 28, 250, 27, 15, C.muted);
    if (i < reqs.length - 1) addLine(s, 858, y + 66, 314, 0, C.grid, 1);
  });
  addMetric(s, "200 MHz", "목표 주파수", 72, 475, 205, C.teal, 30);
  addMetric(s, "200 MEvents/s", "처리율 상한", 310, 475, 245, C.cyan, 30);
  addMetric(s, "SRAM 제외", "코어 PPA 경계", 588, 475, 205, C.magenta, 30);
  addText(s, "설계 경계  |  pad · package · external SRAM 제외", 72, 620, 700, 28, 14, C.muted);
  note(s,
    "과제 요구사항을 설계 사양으로 구체화한 내용입니다. 입력은 공식 NRV DELTA 형식의 32비트 이벤트 패킷이며, 센서 좌표 960 곱하기 720을 중심 좌표로 이동한 뒤 방향 회전을 수행합니다. 결과는 4096 곱하기 2048 월드 메모리의 23비트 주소로 출력합니다. 메모리는 코어 외부 SRAM으로 가정해 동일 주소 충돌이나 누적 정책은 상위 시스템에서 결정하도록 했습니다. 성능 목표는 200메가헤르츠, 즉 매 사이클 한 이벤트를 받을 때 최대 2억 이벤트 매초입니다. 보고되는 면적과 전력은 매퍼 코어 기준이며 패드, 패키지, 외부 SRAM은 포함하지 않습니다.",
    "주최 측 오리엔테이션 PDF; docs/01_설계사양서.md" );
  notes.push(["과제 정의", s]);
}

// 3. Dataset
{
  const s = baseSlide("공식 데이터 특성", "DATA", 3);
  await addImage(s, datasetComparison, 62, 145, 574, 388, "Official DELTA dataset comparison", "contain");
  addText(s, "3개 시퀀스 / 약 1.59초", 76, 546, 310, 30, 17, C.white, true);
  addText(s, "960 × 720 · ON/OFF polarity · frame marker", 76, 580, 520, 26, 14, C.muted);
  const chart = s.charts.add("bar", {
    position: { left: 670, top: 145, width: 530, height: 410 },
    title: "평균 이벤트율 / 설계 처리율",
    titlePlacement: "aboveChart",
    titleTextStyle: { typeface: FONT, fontSize: 18, fill: C.white, bold: true },
    categories: ["09-22 B", "09-22 A", "09-15", "Mapper"],
    series: [{
      name: "MEvents/s",
      values: [47.4, 54.4, 54.6, 200.0],
      fill: C.teal,
      points: [{ idx: 3, fill: C.magenta }],
      valuesFormatCode: "0.0",
    }],
    barOptions: { direction: "bar", grouping: "clustered", gapWidth: 48 },
    hasLegend: false,
    xAxis: { min: 0, max: 220, majorUnit: 50, numberFormatCode: "0", textStyle: { typeface: FONT, fontSize: 11, fill: C.muted }, majorGridlines: { style: "solid", fill: C.grid, width: 1 }, line: { style: "solid", fill: C.grid, width: 1 } },
    yAxis: { textStyle: { typeface: FONT, fontSize: 12, fill: C.ink }, line: { style: "solid", fill: C.grid, width: 1 } },
    dataLabels: { showValue: true, position: "outEnd", textStyle: { typeface: FONT, fontSize: 12, fill: C.white, bold: true } },
    chartFill: C.bg,
    chartLine: { fill: "none", width: 0 },
    plotAreaFill: C.bg,
    plotAreaLine: { fill: "none", width: 0 },
  });
  applyPresentationChartFont(chart, { fontFamily: FONT });
  addPill(s, "최대 평균 대비 약 3.6× 처리 여유", 790, 584, 330, C.teal);
  note(s,
    "주최 측에서 제공한 세 개의 DELTA 데이터 파일을 직접 파싱했습니다. 모든 시퀀스의 센서 해상도는 960 곱하기 720이고, 약 1.59초 동안 각각 약 7천5백만 개에서 8천8백만 개의 이벤트가 들어 있습니다. 평균 이벤트율은 초당 4천7백만에서 5천5백만 이벤트 수준입니다. 설계 처리율 2억 이벤트 매초는 가장 높은 평균치보다 약 3.6배 큽니다. 다만 평균값은 순간 버스트를 보장하지 않기 때문에 실제 시스템에서는 입력 FIFO 또는 버스트 흡수 구조를 추가하는 것이 안전합니다. 기능 검증에는 9월 15일 데이터의 첫 4096개 패킷을 사용했습니다.",
    "공식 NRV DELTA 데이터셋 3종; vectors/real_packets_4096.hex" );
  notes.push(["공식 데이터 특성", s]);
}

// 4. Architecture
{
  const s = baseSlide("시스템 구조", "ARCHITECTURE", 4);
  const xs = [70, 300, 545, 790, 1030];
  const labs = [
    ["DELTA 입력", "32-bit / ready-valid", C.cyan],
    ["패킷 디코더", "column · group · mask", C.teal],
    ["3-Mul 회전", "Q1.14 / 4-cycle", C.magenta],
    ["경계 검사", "clip · drop counter", C.yellow],
    ["SRAM 주소", "23-bit / write pulse", C.cyan],
  ];
  labs.forEach((d, i) => {
    addNode(s, d[0], xs[i], 230, i === 4 ? 180 : 185, 102, d[2], d[1]);
    if (i < labs.length - 1) addArrow(s, xs[i] + 191, 272, 44, 18, C.teal);
  });
  addText(s, "event stream", 88, 177, 160, 28, 15, C.muted, true);
  addText(s, "world update", 1060, 177, 150, 28, 15, C.muted, true, "right");
  addLine(s, 70, 393, 1140, 0, C.grid, 1);
  addText(s, "전역 stall 경로", 70, 420, 180, 34, 20, C.white, true);
  addText(s, "mem_ready", 314, 422, 116, 28, 15, C.yellow, true, "center", MONO);
  addArrow(s, 438, 427, 50, 17, C.yellow);
  addText(s, "mapper valid", 500, 422, 140, 28, 15, C.magenta, true, "center", MONO);
  addArrow(s, 648, 427, 50, 17, C.yellow);
  addText(s, "decoder ready", 710, 422, 150, 28, 15, C.teal, true, "center", MONO);
  addArrow(s, 870, 427, 50, 17, C.yellow);
  addText(s, "pkt_ready", 932, 422, 140, 28, 15, C.cyan, true, "center", MONO);
  addMetric(s, "4 cycle", "좌표 변환 latency", 70, 520, 230, C.magenta, 32);
  addMetric(s, "1 event/cycle", "steady-state throughput", 355, 520, 260, C.teal, 32);
  addMetric(s, "lossless", "backpressure 적용", 670, 520, 220, C.yellow, 32);
  addMetric(s, "observable", "복원·drop·error counter", 945, 520, 260, C.cyan, 30);
  note(s,
    "전체 구조는 다섯 단계입니다. DELTA 입력을 디코더가 해석해 개별 이벤트로 직렬화하고, 3곱셈 회전기가 좌표를 변환합니다. 이어서 월드 범위 검사를 수행한 뒤 유효한 이벤트만 외부 SRAM 쓰기 주소와 펄스로 출력합니다. 좌표 변환은 네 사이클 파이프라인이지만, 파이프라인이 채워진 뒤에는 매 사이클 한 이벤트 처리 구조입니다. 하위 메모리가 준비되지 않으면 valid와 데이터가 함께 정지하고, 이 정지가 디코더의 packet ready까지 전달됩니다. 따라서 입력 데이터 손실 없이 backpressure가 유지됩니다. 패킷 수, 복원 이벤트 수, 형식 오류 수, 범위 밖 drop 수를 카운터로 노출해 기능 점검과 실시간 상태 확인을 지원합니다.",
    "rtl/dvs_world_mapper_top.sv; rtl/delta_packet_decoder.sv; rtl/world_coord_mapper_3mul.sv" );
  notes.push(["시스템 구조", s]);
}

// 5. Decoder
{
  const s = baseSlide("DELTA 패킷 디코딩", "DECODER", 5);
  addText(s, "32-bit packet", 62, 135, 180, 28, 16, C.muted, true, "left", MONO);
  const fields = [
    ["type", 62, 120, C.magenta], ["mirror / frame", 182, 200, C.yellow],
    ["column / group", 382, 330, C.cyan], ["mask / polarity", 712, 458, C.teal],
  ];
  fields.forEach((f) => {
    const q = addShape(s, "rect", f[1], 178, f[2], 70, C.panel2, f[3], 1);
    q.text = f[0];
    q.text.style = { typeface: MONO, fontSize: 17, bold: true, color: C.white, alignment: "center", verticalAlignment: "middle", autoFit: "shrinkText" };
  });
  const states = [
    ["COLUMN", "열 문맥 갱신", C.cyan], ["SGROUP", "OFF → ON", C.teal],
    ["MGROUP", "group1 → group2", C.magenta], ["EVENT", "lowest-bit 우선", C.yellow],
  ];
  states.forEach((d, i) => {
    addNode(s, d[0], 72 + i * 286, 354, 225, 90, d[2], d[1]);
    if (i < states.length - 1) addArrow(s, 304 + i * 286, 390, 44, 18, C.teal);
  });
  addText(s, "직렬화 순서", 72, 489, 180, 30, 19, C.white, true);
  addText(s, "SGROUP  OFF[7:0] → ON[7:0]    |    MGROUP  group1[7:0] → group2[15:8]", 72, 527, 900, 32, 16, C.ink, false, "left", MONO);
  addPill(s, "mask 잔존 시 pkt_ready = 0", 948, 521, 260, C.yellow);
  addMetric(s, "최대 16", "패킷당 직렬 이벤트", 72, 595, 220, C.teal, 30);
  addMetric(s, "3종", "packet · event · error counter", 347, 595, 250, C.cyan, 30);
  addMetric(s, "무손실", "ready/valid handshake", 652, 595, 230, C.yellow, 30);
  addMetric(s, "mirror 대응", "group2 주소 반전", 937, 595, 250, C.magenta, 27);
  note(s,
    "공식 DELTA 스트림은 픽셀 하나가 패킷 하나인 단순 형식이 아닙니다. COLUMN 패킷이 현재 열과 mirror, frame 문맥을 갱신하고, SGROUP과 MGROUP 패킷의 비트 마스크가 여러 이벤트를 압축해 담습니다. 디코더는 OFF 마스크, ON 마스크 또는 두 row group을 정해진 순서대로 한 비트씩 꺼내 개별 이벤트로 복원합니다. 가장 낮은 활성 비트를 먼저 선택해 순서를 결정했고, 마스크가 남아 있는 동안 새 패킷 수신을 막습니다. MGROUP의 두 번째 그룹은 mirror 상태에 따라 행 주소 계산이 달라집니다. 타임스탬프와 프레임 종료 패킷은 메타데이터로 소비하며 이벤트로 출력하지 않습니다.",
    "공식 NRV DELTA packet definition; rtl/delta_packet_decoder.sv" );
  notes.push(["DELTA 패킷 디코딩", s]);
}

// 6. 3-multiplier
{
  const s = baseSlide("3-Multiplier 좌표 변환", "DATAPATH", 6);
  addShape(s, "roundRect", 62, 145, 505, 327, C.panel, C.grid, 1, "rounded-2xl");
  addShape(s, "roundRect", 620, 145, 598, 327, C.panel, C.teal, 1.6, "rounded-2xl");
  addText(s, "기존 4곱셈", 91, 169, 210, 32, 20, C.muted, true);
  addText(s, "4", 88, 210, 105, 106, 72, C.white, true, "center", MONO);
  addText(s, "x′ = c·u − s·v\ny′ = s·u + c·v", 218, 214, 300, 110, 25, C.ink, false, "left", MONO);
  addText(s, "multiplier = 4", 218, 349, 240, 30, 17, C.muted, false, "left", MONO);
  addText(s, "제안 3곱셈", 652, 169, 220, 32, 20, C.teal, true);
  addText(s, "3", 650, 210, 105, 106, 72, C.teal, true, "center", MONO);
  addText(s, "p = c·(u+v)\nq = (s−c)·u\nr = (s+c)·v", 790, 203, 310, 128, 23, C.white, false, "left", MONO);
  addText(s, "x′ = p−r    y′ = p+q", 790, 350, 340, 34, 21, C.yellow, true, "left", MONO);
  addPill(s, "곱셈기 25% 감소", 906, 403, 220, C.teal);
  addText(s, "Q1.14 좌표식", 62, 505, 210, 34, 20, C.white, true);
  addText(s, "u=x−480  ·  v=y−360  ·  X=X0+round(x′)  ·  Y=Y0+round(y′)", 62, 548, 1120, 34, 19, C.ink, false, "left", MONO);
  const stages = ["S0 중심 이동", "S1 pre-add", "S2 multiply", "S3 add/sub", "S4 주소"];
  stages.forEach((d, i) => {
    addNode(s, d, 62 + i * 231, 611, 190, 53, i === 2 ? C.magenta : C.cyan);
    if (i < stages.length - 1) addArrow(s, 258 + i * 231, 628, 28, 15, C.teal);
  });
  note(s,
    "일반적인 2차원 회전식은 코사인과 사인을 각각 두 번 사용해 곱셈기 네 개가 필요합니다. 본 설계는 세 개의 중간값 p, q, r을 만들고 x 프라임은 p 빼기 r, y 프라임은 p 더하기 q로 복원하는 3곱셈 구조를 사용했습니다. 따라서 기능은 같지만 곱셈기 수를 25퍼센트 줄입니다. 센서 중심은 480, 360으로 이동하고 회전 결과에 월드 기준점 X0, Y0를 더합니다. 사인과 코사인은 signed Q1.14 고정소수점이며, 오른쪽 시프트 전에 반 LSB를 더하는 대칭 반올림을 적용했습니다. 전체 경로는 네 사이클 파이프라인으로 분할했고 valid와 데이터가 같은 조건에서 정지하도록 설계했습니다.",
    "rtl/world_coord_mapper_3mul.sv; docs/03_설계결과분석.md" );
  notes.push(["3-Multiplier 좌표 변환", s]);
}

// 7. Mapping
{
  const s = baseSlide("메모리 매핑", "ADDRESS", 7);
  addText(s, "SENSOR", 72, 151, 260, 28, 15, C.cyan, true, "center", MONO);
  addShape(s, "rect", 72, 190, 300, 270, C.panel, C.cyan, 2);
  for (let i = 1; i < 6; i++) addLine(s, 72 + i * 50, 190, 0, 270, C.grid, 1);
  for (let i = 1; i < 6; i++) addLine(s, 72, 190 + i * 45, 300, 0, C.grid, 1);
  addShape(s, "ellipse", 273, 325, 20, 20, C.magenta, "none", 0);
  addText(s, "(x, y)", 293, 310, 75, 28, 16, C.magenta, true, "right", MONO);
  addText(s, "960 × 720", 72, 470, 300, 30, 18, C.white, true, "center");
  addArrow(s, 414, 306, 92, 28, C.teal);
  addText(s, "rotation\n+ origin", 419, 347, 84, 54, 15, C.teal, true, "center", MONO);
  addText(s, "WORLD MEMORY", 556, 151, 600, 28, 15, C.yellow, true, "center", MONO);
  addShape(s, "rect", 556, 190, 600, 270, C.panel, C.yellow, 2);
  for (let i = 1; i < 12; i++) addLine(s, 556 + i * 50, 190, 0, 270, C.grid, 1);
  for (let i = 1; i < 6; i++) addLine(s, 556, 190 + i * 45, 600, 0, C.grid, 1);
  addShape(s, "ellipse", 828, 278, 20, 20, C.teal, "none", 0);
  addText(s, "(X, Y)", 848, 263, 88, 28, 16, C.teal, true, "left", MONO);
  addText(s, "4096 × 2048", 556, 470, 600, 30, 18, C.white, true, "center");
  addShape(s, "roundRect", 72, 540, 1084, 108, C.panel2, C.grid, 1, "rounded-xl");
  addText(s, "addr = { world_y[10:0], world_x[11:0] }", 103, 557, 660, 36, 23, C.white, true, "left", MONO);
  addText(s, "23 bit", 920, 557, 185, 36, 28, C.yellow, true, "right", MONO);
  addText(s, "범위 내 → write valid    |    범위 밖 → drop counter", 103, 604, 820, 25, 16, C.muted, false, "left", MONO);
  note(s,
    "좌표 매핑은 센서의 픽셀 이벤트를 더 큰 월드 메모리 좌표로 옮기는 단계입니다. 입력 픽셀은 센서 중심을 원점으로 바꾸고, 사인과 코사인 계수로 방향만 회전한 후 월드 원점을 더합니다. 계산된 X와 Y가 각각 0 이상 4096 미만, 0 이상 2048 미만이면 유효 주소로 출력합니다. 주소는 Y의 11비트와 X의 12비트를 이어 붙인 23비트 값이므로 Y 곱하기 4096 더하기 X와 동일합니다. 범위를 벗어난 이벤트는 메모리 쓰기를 발생시키지 않고 drop 카운터만 증가합니다. 동일 주소에 여러 이벤트가 들어올 때의 누적, 포화, 덮어쓰기 정책은 SRAM 인터페이스 바깥으로 분리했습니다.",
    "rtl/world_coord_mapper_3mul.sv; rtl/dvs_world_mapper_top.sv" );
  notes.push(["메모리 매핑", s]);
}

// 8. RTL verification
{
  const s = baseSlide("RTL 기능 검증", "VERIFY", 8);
  addText(s, "Directed sequence", 62, 140, 300, 30, 17, C.cyan, true, "left", MONO);
  const pkts = [
    ["COLUMN", C.cyan], ["SGROUP", C.teal], ["EVENT 0", C.magenta], ["EVENT 1", C.magenta],
    ["MGROUP", C.yellow], ["EVENT 2", C.magenta], ["FRAME END", C.cyan],
  ];
  pkts.forEach((d, i) => {
    const x = 62 + i * 164;
    addNode(s, d[0], x, 196, 132, 66, d[1]);
    if (i < pkts.length - 1) addArrow(s, x + 137, 220, 22, 13, C.grid);
  });
  addLine(s, 62, 309, 1134, 0, C.grid, 1);
  addText(s, "검증 항목", 62, 337, 180, 30, 20, C.white, true);
  const checks = [
    ["좌표 항등", "(480,360) → (2048,1024)", C.teal],
    ["90° 회전", "Q1.14 sin/cos exact", C.cyan],
    ["backpressure", "mem_ready=0 안정성", C.yellow],
    ["범위 처리", "drop=1 / no write", C.magenta],
  ];
  checks.forEach((d, i) => {
    const y = 386 + i * 54;
    addText(s, "PASS", 72, y, 76, 28, 14, d[2], true, "center", MONO);
    addText(s, d[0], 168, y, 190, 28, 17, C.white, true);
    addText(s, d[1], 374, y, 320, 28, 15, C.muted, false, "left", MONO);
    addLine(s, 72, y + 40, 628, 0, C.grid, 1);
  });
  addShape(s, "roundRect", 760, 354, 440, 246, C.panel, C.teal, 1.5, "rounded-2xl");
  addText(s, "WORLD_MAPPER_TEST_PASS", 792, 382, 374, 34, 22, C.teal, true, "center", MONO);
  addMetric(s, "8", "packet words", 796, 445, 100, C.cyan, 32);
  addMetric(s, "4", "decoded", 916, 445, 100, C.teal, 32);
  addMetric(s, "3", "mapped", 1036, 445, 100, C.yellow, 32);
  addText(s, "dropped = 1", 828, 553, 306, 28, 16, C.magenta, true, "center", MONO);
  note(s,
    "첫 번째 검증은 의도적으로 만든 짧은 패킷 열을 이용한 RTL 기능 점검입니다. COLUMN, SGROUP, MGROUP, frame end를 조합해 패킷 문맥과 마스크 직렬화를 확인했습니다. 항등 회전에서는 센서 중심 픽셀 480, 360이 월드 중심 2048, 1024로 변환되는지 확인했고, 90도 회전과 극성 전달도 검사했습니다. 메모리 ready를 강제로 낮췄을 때 valid와 주소가 변하지 않는지 확인해 backpressure 안정성을 검증했습니다. 또한 범위를 벗어난 좌표는 write 없이 drop 카운터만 증가해야 합니다. 최종 로그는 8개 패킷에서 4개 이벤트를 복원하고 3개를 매핑, 1개를 드롭해 예상값과 일치했습니다.",
    "tb/tb_dvs_world_mapper.sv; reports/xcelium/rtl_test.log" );
  notes.push(["RTL 기능 검증", s]);
}

// 9. Real data
{
  const s = baseSlide("실데이터 검증", "REAL DATA", 9);
  await addImage(s, datasetMontage, 575, 143, 640, 455, "Official 2026-09-15 DELTA event montage", "contain");
  addMetric(s, "4,096", "공식 packet words", 62, 158, 420, C.cyan, 40);
  addMetric(s, "3,321", "복원 event", 62, 275, 420, C.teal, 40);
  addMetric(s, "0", "format error", 62, 392, 420, C.magenta, 40);
  addMetric(s, "100%", "Python golden exact match", 62, 509, 420, C.yellow, 40);
  addShape(s, "roundRect", 575, 613, 640, 48, C.panel, C.teal, 1.2, "rounded-xl");
  addText(s, "WORLD_MAPPER_REAL_DATA_PASS  packets=4096  events=3321  errors=0", 596, 621, 598, 31, 15, C.teal, true, "center", MONO);
  note(s,
    "두 번째 검증은 공식 데이터 자체를 이용한 교차 검증입니다. 9월 15일 시퀀스에서 첫 COLUMN 패킷 이후 4096개 패킷을 추출했고, Python 골든 모델과 RTL에 동일한 회전 계수와 월드 원점을 적용했습니다. 이 구간에서 RTL은 3321개 이벤트를 복원했습니다. 각 이벤트의 X, Y, 극성, 월드 주소를 골든 모델과 순서대로 비교했으며 불일치는 0건이었습니다. 데이터 몽타주는 같은 원본 이벤트를 시간 구간별로 시각화한 것으로 ON과 OFF 이벤트의 공간 분포를 보여줍니다. 이 검증을 통해 단순한 몇 개 테스트 벡터뿐 아니라 실제 압축 패킷의 column, group, mirror, polarity 조합까지 확인했습니다.",
    "공식 2026-09-15 DELTA 데이터; scripts/generate_real_vectors.py; tb/tb_dvs_world_mapper_real.sv" );
  notes.push(["실데이터 검증", s]);
}

// 10. Synthesis and timing
{
  const s = baseSlide("합성 및 타이밍", "GENUS", 10);
  addMetric(s, "3,770", "standard cells", 62, 150, 200, C.cyan, 35);
  addMetric(s, "513", "sequential", 292, 150, 180, C.teal, 35);
  addMetric(s, "3,257", "combinational", 502, 150, 200, C.magenta, 35);
  addMetric(s, "+0.408 ns", "setup WNS @ 5.0 ns", 732, 150, 230, C.yellow, 34);
  addMetric(s, "0.000 ns", "setup TNS", 992, 150, 206, C.green, 34);
  addShape(s, "roundRect", 62, 287, 674, 330, C.panel, C.grid, 1, "rounded-2xl");
  addText(s, "합성 결과", 91, 309, 180, 32, 20, C.white, true);
  addText(s, "9716.220 µm²", 91, 355, 400, 60, 42, C.teal, true, "left", MONO);
  addText(s, "cell area", 96, 417, 220, 26, 15, C.muted, false, "left", MONO);
  addText(s, "0.789289 mW", 91, 474, 400, 56, 38, C.cyan, true, "left", MONO);
  addText(s, "vectorless total power", 96, 532, 280, 25, 15, C.muted, false, "left", MONO);
  addPill(s, "Cadence Genus 23.14 · slow 0.9 V · 125 °C", 92, 571, 500, C.yellow);
  addShape(s, "roundRect", 780, 287, 418, 330, C.panel2, C.teal, 1.4, "rounded-2xl");
  addText(s, "5.0 ns", 815, 321, 348, 72, 52, C.white, true, "center", MONO);
  addText(s, "target clock", 815, 389, 348, 26, 15, C.muted, false, "center");
  addText(s, "200 MHz", 815, 441, 348, 72, 52, C.teal, true, "center", MONO);
  addText(s, "동작 주파수 충족", 815, 512, 348, 28, 18, C.white, true, "center");
  addText(s, "critical path 4.592 ns", 815, 560, 348, 26, 15, C.muted, false, "center", MONO);
  note(s,
    "합성은 Cadence Genus 23.14와 gpdk045 표준셀 라이브러리의 slow 0.9볼트, 125도 조건에서 수행했습니다. 스캔 플립플롭은 사용하지 않도록 제한했고, 최종 셀 수는 3770개입니다. 이 가운데 순차 셀은 513개, 조합 셀은 3257개이며 합성 셀 면적은 9716.220 제곱마이크로미터입니다. 5나노초 클럭에서 setup WNS는 플러스 0.408나노초, TNS는 0으로 타이밍 제약을 충족했습니다. vectorless activity 기반 총전력은 0.789289밀리와트입니다. 이 값은 시뮬레이션 토글을 반영한 signoff 전력이 아니라 합성 단계의 상대 비교용 추정값입니다.",
    "reports/genus/final_area.rpt; final_timing.rpt; final_power.rpt" );
  notes.push(["합성 및 타이밍", s]);
}

// 11. Place route and post-sim
{
  const s = baseSlide("배치배선 및 Post-Sim", "INNOVUS", 11);
  await addImage(s, layoutPng, 62, 143, 735, 478, "Actual routed DEF visualization with signal and power routes", "contain");
  addText(s, "실제 final DEF 기반 시각화", 76, 604, 420, 25, 14, C.muted);
  addMetric(s, "3,793", "instances", 835, 150, 160, C.cyan, 32);
  addMetric(s, "63.583%", "core density", 1030, 150, 170, C.teal, 31);
  addMetric(s, "+0.056 ns", "setup WNS", 835, 259, 160, C.yellow, 30);
  addMetric(s, "+0.302 ns", "hold WNS", 1030, 259, 170, C.green, 30);
  addMetric(s, "0", "DRC violation", 835, 368, 160, C.magenta, 32);
  addMetric(s, "0", "connectivity issue", 1030, 368, 170, C.magenta, 32);
  addMetric(s, "0.8705 mW", "post-route power", 835, 477, 365, C.teal, 34);
  addShape(s, "roundRect", 835, 585, 365, 58, C.panel, C.teal, 1.4, "rounded-xl");
  addText(s, "POSTSIM PASS  addr=4,196,352", 852, 596, 330, 34, 16, C.teal, true, "center", MONO);
  note(s,
    "배치배선은 Innovus 23.14로 진행했습니다. 최종 인스턴스 수는 3793개, 코어 밀도는 63.583퍼센트입니다. 배선 후 setup WNS는 플러스 0.056나노초, hold WNS는 플러스 0.302나노초이고 두 조건 모두 TNS와 위반 경로가 0입니다. Innovus의 최종 검사에서 DRC 위반은 없었고 connectivity 문제도 없었습니다. 배선 저항과 용량을 반영한 총전력은 0.870542밀리와트입니다. 화면의 레이아웃은 최종 DEF에서 3793개 컴포넌트와 3만1460개 신호 배선 구간, 전원 배선 구간을 직접 읽어 만든 시각화입니다. 추출 SDF를 gate netlist에 적용한 포스트 시뮬레이션도 기대 주소 4196352와 일치해 통과했습니다.",
    "reports/innovus/final_route.def; final_timing.rpt; final_power.rpt; reports/xcelium/postsim.log" );
  notes.push(["배치배선 및 Post-Sim", s]);
}

// 12. Results
{
  const s = baseSlide("설계 결과", "SUMMARY", 12);
  addText(s, "200 MHz", 62, 150, 340, 72, 50, C.teal, true, "left", MONO);
  addText(s, "동작 주파수", 67, 220, 220, 28, 16, C.muted);
  addText(s, "9,968.958 µm²", 460, 150, 420, 72, 45, C.cyan, true, "left", MONO);
  addText(s, "배치배선 cell area", 465, 220, 260, 28, 16, C.muted);
  addText(s, "0.8705 mW", 930, 150, 300, 72, 45, C.magenta, true, "left", MONO);
  addText(s, "post-route power", 935, 220, 250, 28, 16, C.muted);
  addLine(s, 62, 281, 1158, 0, C.grid, 1);
  addText(s, "제출 결과물", 62, 314, 280, 34, 22, C.white, true);
  const items = ["RTL / testbench", "합성 netlist / SDC", "GDS / DEF / SPEF / SDF", "기능검증 로그", "PPA / timing reports", "상세보고서 / 발표자료"];
  items.forEach((d, i) => {
    const col = i % 2;
    const row = Math.floor(i / 2);
    addText(s, "✓", 74 + col * 365, 368 + row * 58, 38, 28, 18, C.teal, true, "center");
    addText(s, d, 122 + col * 365, 366 + row * 58, 300, 30, 17, C.ink, true);
  });
  addShape(s, "roundRect", 820, 314, 400, 250, C.panel, C.grid, 1, "rounded-2xl");
  addText(s, "핵심 판단", 852, 338, 330, 34, 21, C.white, true);
  addText(s, "공식 데이터 exact match", 852, 390, 330, 28, 18, C.teal, true);
  addText(s, "setup · hold · DRC · connectivity  0 violation", 852, 427, 330, 42, 16, C.ink, false, "left", MONO);
  addText(s, "3-Mul 구조 / 1 event per cycle", 852, 486, 330, 30, 17, C.yellow, true, "left", MONO);
  addPill(s, "제출 준비 완료", 887, 584, 268, C.teal);
  addText(s, "확장 과제  |  VCD/SAIF 전력 · burst FIFO · programmable homography", 62, 635, 740, 24, 14, C.muted);
  note(s,
    "최종 결과를 정리하겠습니다. 설계는 200메가헤르츠를 충족했고 배치배선 셀 면적은 9968.958 제곱마이크로미터, post-route 총전력은 약 0.8705밀리와트입니다. 공식 데이터 4096개 패킷에 대한 Python 골든 모델 비교는 100퍼센트 일치했습니다. setup과 hold 위반, DRC 위반, connectivity 문제는 모두 0이며 SDF를 적용한 포스트 시뮬레이션도 통과했습니다. 제출 폴더에는 RTL과 테스트벤치, 합성·배치배선 산출물, GDS와 DEF, SDF와 SPEF, 검증 로그, PPA 보고서, 상세보고서와 발표 자료를 함께 정리했습니다. 향후에는 실제 토글 기반 VCD 또는 SAIF 전력 분석, 입력 burst FIFO, 렌즈 왜곡과 투시 변환을 포함하는 programmable homography로 확장할 수 있습니다. 이상으로 발표를 마치겠습니다.",
    "Genus/Innovus/Xcelium final reports; output submission inventory" );
  notes.push(["설계 결과", s]);
}

const outputDir = path.join(projectDir, "output", "ppt");
const stagingDir = path.join(projectDir, ".codex-finalizer");
const renderDir = path.join(projectDir, "output", "ppt_render");
await fs.mkdir(outputDir, { recursive: true });
await fs.mkdir(stagingDir, { recursive: true });
await fs.mkdir(renderDir, { recursive: true });

const finalPath = path.join(outputDir, "NEXUS_2차_최종발표_10분.pptx");
const candidatePath = path.join(stagingDir, "NEXUS_phase2_candidate.pptx");
await (await PresentationFile.exportPptx(presentation)).save(candidatePath);

const requirements = {
  explicitTotalSlideCount: 12,
  requiredNativeTableOwnerSlides: [],
  requiredNativeChartOwnerSlides: [3],
  materializeLiteralChartWorkbooks: true,
};
const fontPolicy = { basis: "user_request", families: ["Malgun Gothic"] };
await finalizePresentation({
  ...requirements,
  workspaceDir: projectDir,
  candidatePath,
  finalPath,
  pythonExecutable: runtimePython,
  integrityValidatorPath: path.join(skillDir, "container_tools/inspect_presentation_package_integrity.py"),
  layoutValidatorPath: path.join(skillDir, "container_tools/inspect_presentation_layout_geometry.py"),
  layoutArgs: ["--expected-slide-size-emu", "12192000,6858000", "--validate-bullet-geometry", "--validate-heading-fit"],
  requiredNativeTableOwnerSlides: [],
  fontPolicy,
  verifyArtifactToolImport: true,
  receiptPath: path.join(stagingDir, "NEXUS_2차_최종발표_10분.validation_v3.json"),
});

const finalDeck = await PresentationFile.importPptx(await FileBlob.load(finalPath));
for (let i = 0; i < 12; i += 1) {
  const slide = finalDeck.slides.getItem(i);
  const png = await finalDeck.export({ slide, format: "png", scale: 1 });
  await fs.writeFile(path.join(renderDir, `slide-${String(i + 1).padStart(2, "0")}.png`), new Uint8Array(await png.arrayBuffer()));
}
const montage = await finalDeck.export({ format: "png", montage: { format: "png", width: 1600, slideWidth: 380, padding: 20, gap: 18, background: "#D9E1E8", columns: 3 } });
await fs.writeFile(path.join(renderDir, "contact_sheet.png"), new Uint8Array(await montage.arrayBuffer()));

const scriptText = notes.map(([title, slide], i) => {
  const body = speakerScript.get(slide) ?? "";
  return `[${i + 1}] ${title}\n${body}\n`;
}).join("\n");
await fs.writeFile(path.join(outputDir, "NEXUS_2차_10분_발표대본.txt"), scriptText, "utf8");

console.log(`PRESENTATION_BUILD_PASS ${finalPath}`);
