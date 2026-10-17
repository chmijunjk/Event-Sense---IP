// NEXUS phase-2 presentation (DELTA AER World Mapper), 16:9 wide, Korean.
//
//   npm install pptxgenjs@3.12.0
//   node build_deck.js [out.pptx] [apply_theme.js]
//
// Numbers come from ../03_월드맵 (world maps, throughput), ../04_RTL보완
// (frame-sync revision, verification, area estimate, contest-server results in
// server/results) and the draft's Genus / Innovus reports in
// ../01_팀원초안/reports.  img/layout_final.png is drawn from the final DEF by
// ../06_제출/render_layout.py --bare.  Speaker notes are the narration for the
// 10-minute video.
const path = require("path");
const fs = require("fs");
const pptxgen = require("pptxgenjs");

const OUT = process.argv[2] || path.join(__dirname, "NEXUS_2차_발표.pptx");
const APPLY_THEME = process.argv[3];
const IMG = (name) => path.join(__dirname, "img", name);
const THETA = JSON.parse(fs.readFileSync(path.join(__dirname, "theta_series.json"), "utf8"));

const THEME = {
  name: "NEXUS World Mapper",
  headFontFace: "Malgun Gothic",
  bodyFontFace: "Malgun Gothic",
  colors: {
    dk1: "18202C", lt1: "FFFFFF", dk2: "0F1B2D", lt2: "EEF2F7",
    accent1: "E5484D", accent2: "3E63DD", accent3: "12A594", accent4: "E8961E",
    accent5: "5B6B80", accent6: "C8D1DC", hlink: "3E63DD", folHlink: "6E56CF",
  },
};
const HEX = THEME.colors;

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.333 x 7.5 in
pres.author = "NEXUS";
pres.company = "NEXUS";
pres.title = "DELTA AER World Mapper - NEXUS 2차 과제 발표";
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
const C = pres.SchemeColor;
const S = pres.ShapeType;

// ------------------------------------------------------------------ layouts
const FOOTER = "NEXUS · DELTA AER World Mapper · 제27회 대한민국 반도체설계대전 2차 과제";

pres.defineSlideMaster({
  title: "TITLE_DARK",
  background: { color: C.text2 },
  objects: [
    { placeholder: { options: { name: "kicker", type: "body", x: 0.6, y: 1.15, w: 6.3, h: 0.4, fontSize: 14, color: C.accent6, margin: 0 }, text: "" } },
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 1.7, w: 6.3, h: 2.0, fontSize: 44, bold: true, color: C.background1, valign: "top", align: "left", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "subtitle", type: "body", x: 0.6, y: 3.85, w: 6.0, h: 1.2, fontSize: 18, color: C.accent6, valign: "top", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "meta", type: "body", x: 0.6, y: 6.25, w: 6.0, h: 0.45, fontSize: 14, color: C.accent6, margin: 0 }, text: "" } },
  ],
});

pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: C.background1 },
  objects: [
    { placeholder: { options: { name: "kicker", type: "body", x: 1.02, y: 0.4, w: 9.0, h: 0.32, fontSize: 13, bold: true, color: C.accent5, margin: 0, valign: "middle" }, text: "" } },
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.78, w: 12.13, h: 0.7, fontSize: 30, bold: true, color: C.text1, margin: 0, valign: "top", align: "left" }, text: "" } },
    { text: { text: FOOTER, options: { x: 0.6, y: 7.0, w: 9.0, h: 0.3, fontSize: 10, color: C.accent5, margin: 0 } } },
  ],
  slideNumber: { x: 12.13, y: 7.0, w: 0.6, h: 0.3, fontSize: 10, color: C.accent5, align: "right" },
});

pres.defineSlideMaster({
  title: "CLOSING_DARK",
  background: { color: C.text2 },
  objects: [
    { placeholder: { options: { name: "kicker", type: "body", x: 1.02, y: 0.4, w: 9.0, h: 0.32, fontSize: 13, bold: true, color: C.accent6, margin: 0, valign: "middle" }, text: "" } },
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 0.78, w: 12.13, h: 0.7, fontSize: 30, bold: true, color: C.background1, margin: 0, valign: "top", align: "left" }, text: "" } },
  ],
  slideNumber: { x: 12.13, y: 7.0, w: 0.6, h: 0.3, fontSize: 10, color: C.accent6, align: "right" },
});

// ------------------------------------------------------------------ helpers
const T = (opts) => Object.assign({ isTextBox: true, margin: 0, color: C.text1, fontSize: 15, valign: "top", lang: "ko-KR" }, opts);
let shapeId = 0;
const nm = (base) => `${base}-${++shapeId}`;

// The motif: an ON (red) and an OFF (blue) event dot before every kicker.
function motif(slide, dark) {
  slide.addShape(S.ellipse, { x: 0.6, y: 0.49, w: 0.14, h: 0.14, fill: { color: C.accent1 }, line: { color: C.accent1, width: 0.5 }, objectName: nm("motif-on") });
  slide.addShape(S.ellipse, { x: 0.79, y: 0.49, w: 0.14, h: 0.14, fill: { color: C.accent2 }, line: { color: dark ? C.accent2 : C.accent2, width: 0.5 }, objectName: nm("motif-off") });
}

// Sections are opened just before their first slide.
const opened = new Set();
function addSlide(masterName, section) {
  if (!opened.has(section)) {
    pres.addSection({ title: section });
    opened.add(section);
  }
  return pres.addSlide({ masterName, sectionTitle: section });
}

function content(section, kicker, title) {
  const s = addSlide("CONTENT", section);
  motif(s, false);
  s.addText(kicker, { placeholder: "kicker" });
  s.addText(title, { placeholder: "title" });
  return s;
}

function panel(slide, x, y, w, h, fill, name) {
  slide.addShape(S.roundRect, { x, y, w, h, rectRadius: 0.08, fill: { color: fill || C.background2 }, line: { color: fill || C.background2, width: 0.75 }, objectName: nm(name || "panel") });
}

function outlineBox(slide, x, y, w, h, color, opts = {}) {
  slide.addShape(S.roundRect, Object.assign({ x, y, w, h, rectRadius: 0.06, fill: { color: opts.fill || C.background1 }, line: { color, width: opts.width || 1.25, dashType: opts.dash || "solid" }, objectName: nm(opts.name || "box") }));
}

function stat(slide, x, y, w, value, label, color, opts = {}) {
  slide.addText(value, T({ x, y, w, h: opts.vh || 0.7, fontSize: opts.size || 34, bold: true, color: color || C.accent2, valign: "bottom", objectName: nm("stat-value"), fit: "none" }));
  slide.addText(label, T({ x, y: y + (opts.vh || 0.7) + 0.06, w, h: opts.lh || 0.6, fontSize: opts.lsize || 12, color: C.accent5, objectName: nm("stat-label") }));
}

function arrow(slide, x1, y1, x2, y2, color, opts = {}) {
  const x = Math.min(x1, x2), y = Math.min(y1, y2);
  slide.addShape(S.line, {
    x, y, w: Math.abs(x2 - x1), h: Math.abs(y2 - y1),
    flipH: x2 < x1, flipV: y2 < y1,
    line: { color: color || C.accent5, width: opts.width || 1.5, endArrowType: opts.noHead ? undefined : "triangle", dashType: opts.dash || "solid" },
    objectName: nm("arrow"),
  });
}

function numberDot(slide, x, y, n, color) {
  slide.addShape(S.ellipse, { x, y, w: 0.42, h: 0.42, fill: { color: color || C.accent2 }, line: { color: color || C.accent2, width: 0.5 }, objectName: nm("num-dot") });
  slide.addText(String(n), T({ x, y, w: 0.42, h: 0.42, fontSize: 15, bold: true, color: C.background1, align: "center", valign: "middle", objectName: nm("num") }));
}

function bullets(items, opts = {}) {
  return items.map((t, i) => ({ text: t, options: { bullet: { indent: 14 }, breakLine: i < items.length - 1, paraSpaceAfter: opts.space || 6 } }));
}

const chartText = { catAxisLabelFontFace: "+mn-lt", valAxisLabelFontFace: "+mn-lt", dataLabelFontFace: "+mn-lt", legendFontFace: "+mn-lt", titleFontFace: "+mn-lt" };

// ================================================================== slides
// 1 ---------------------------------------------------------------- title
{
  const s = addSlide("TITLE_DARK", "도입");
  s.addImage({ path: IMG("title_worldmap_dark.png"), x: 7.0, y: 0.55, w: 6.2, h: 6.15, altText: "공식 롤 녹화를 RTL로 변환해 그린 world map", objectName: "title-worldmap" });
  s.addText("제27회 대한민국 반도체설계대전 · Digital 트랙 2차 과제", { placeholder: "kicker" });
  s.addText("DELTA AER\nWorld Mapper", { placeholder: "title" });
  s.addText("센서 방향이 바뀌어도 이벤트를 world memory의 제자리에 쓰는 하드웨어", { placeholder: "subtitle" });
  s.addText("팀 NEXUS · 2026. 10.", { placeholder: "meta" });
  s.addText("공식 녹화 09-22 16:42:44(롤 +374°)의 RTL 출력으로 그린 world map", T({ x: 7.0, y: 6.8, w: 6.2, h: 0.3, fontSize: 10, color: C.accent6, align: "right", objectName: "title-caption" }));
  s.addNotes("안녕하세요, NEXUS 팀입니다. 2차 과제 발표를 시작하겠습니다. 과제는 위치는 고정된 채 방향만 바뀌는 960×720 이벤트 센서의 출력을, 4096×2048 world memory의 올바른 주소에 쓰는 하드웨어입니다. 오른쪽 그림은 공식 롤 녹화 하나를 저희 RTL로 변환해 그린 world map입니다. 센서가 한 바퀴 넘게 돌았는데도 장면이 한 장으로 정렬됩니다.");
}

// 2 ---------------------------------------------------------------- goal
{
  const s = content("도입", "01 · 과제와 목표", "방향이 바뀌어도 같은 장면은 같은 주소로");
  // world memory with three sensor footprints at different orientations
  panel(s, 0.6, 1.8, 6.4, 3.55, C.background2, "world-panel");
  s.addText("world memory 4096 × 2048", T({ x: 0.85, y: 1.95, w: 4.0, h: 0.35, fontSize: 13, bold: true, color: C.accent5, objectName: "world-label" }));
  const foot = [[-28, C.accent2], [0, C.accent5], [24, C.accent1]];
  foot.forEach(([rot, col], i) => {
    s.addShape(S.rect, { x: 2.75, y: 2.75, w: 2.1, h: 1.58, rotate: rot, fill: { color: col, transparency: 88 }, line: { color: col, width: 1.5 }, objectName: nm("footprint") });
  });
  s.addShape(S.ellipse, { x: 3.74, y: 3.48, w: 0.12, h: 0.12, fill: { color: C.text1 }, line: { color: C.text1 }, objectName: "world-centre" });
  s.addText("(X0, Y0)", T({ x: 3.95, y: 3.36, w: 1.0, h: 0.3, fontSize: 11, color: C.text1, objectName: "centre-label" }));
  s.addText("방향 θ마다 센서 960 × 720이 덮는 자리", T({ x: 0.85, y: 4.9, w: 5.9, h: 0.3, fontSize: 12, color: C.accent5, objectName: "footprint-label" }));
  s.addText([
    { text: "X = X0 + round(cosθ·u − sinθ·v)", options: { breakLine: true } },
    { text: "Y = Y0 + round(sinθ·u + cosθ·v)", options: { breakLine: true } },
    { text: "u = x − 480, v = y − 360,  주소 = {Y[10:0], X[11:0]} (23 bit)", options: { fontSize: 12, color: C.accent5 } },
  ], T({ x: 0.6, y: 5.55, w: 6.4, h: 1.2, fontSize: 15, objectName: "goal-formula" }));

  const goals = [
    ["정확한 매핑", "프레임마다 바뀌는 방향값을 정확히 그 프레임의 이벤트에만 적용", C.accent1],
    ["실시간 처리", "200 MHz에서 공식 데이터(평균 47~55 MEvents/s)를 손실 없이 처리", C.accent2],
    ["끝까지 검증", "공식 녹화 전체를 RTL로 돌려 모델과 비트 단위 비교, 합성·배치배선·post-sim", C.accent3],
  ];
  goals.forEach(([h, b, col], i) => {
    const y = 1.8 + i * 1.68;
    panel(s, 7.5, y, 5.23, 1.45, C.background2, "goal-card");
    numberDot(s, 7.75, y + 0.25, i + 1, col);
    s.addText(h, T({ x: 8.4, y: y + 0.22, w: 4.1, h: 0.42, fontSize: 18, bold: true, objectName: nm("goal-title") }));
    s.addText(b, T({ x: 8.4, y: y + 0.68, w: 4.1, h: 0.7, fontSize: 13.5, color: C.accent5, objectName: nm("goal-body") }));
  });
  s.addNotes("과제의 핵심은 센서가 방향을 바꿔도 같은 장면의 점이 항상 같은 world 주소에 기록되는 것입니다. 이벤트 좌표를 센서 중심 기준으로 회전하고 world 중심을 더해 23비트 주소를 만듭니다. 목표는 세 가지입니다. 방향값을 정확히 그 프레임의 이벤트에만 적용하고, 200메가헤르츠에서 공식 데이터를 손실 없이 처리하며, 공식 녹화 전체를 RTL로 돌려 비트 단위로 확인하는 것입니다.");
}

// 3 ---------------------------------------------------------------- data
{
  const s = content("도입", "02 · 공식 데이터 분석", "방향값은 프레임마다, 1.3 kHz로 바뀌어야 한다");
  const hdr = (t) => ({ text: t, options: { bold: true, color: C.background1, fill: { color: C.text2 }, fontSize: 12.5, valign: "middle" } });
  const cell = (t, o = {}) => ({ text: t, options: Object.assign({ fontSize: 12.5, color: C.text1, valign: "middle" }, o) });
  s.addTable([
    [hdr("녹화"), hdr("움직임"), hdr("이벤트"), hdr("평균 입력률"), hdr("최고 회전 속도")],
    [cell("09-15 14:27:41"), cell("좌우 이동"), cell("8,678만"), cell("54.6 MEv/s"), cell("θ −2.6~0.2°")],
    [cell("09-22 16:42:32"), cell("롤 −324°"), cell("7,534만"), cell("47.4 MEv/s"), cell("521°/s")],
    [cell("09-22 16:42:44"), cell("롤 +374°"), cell("8,808만"), cell("55.5 MEv/s"), cell("619°/s", { bold: true, color: C.accent1 })],
  ], { x: 0.6, y: 1.8, w: 6.6, colW: [1.55, 1.15, 1.05, 1.4, 1.45], rowH: 0.42, border: { type: "solid", pt: 0.75, color: HEX.accent6 }, fill: { color: C.background1 }, margin: [0.04, 0.08, 0.04, 0.08], fontFace: "Malgun Gothic", objectName: "data-table" });
  s.addText("모두 약 1.59초, 960 × 720, ON/OFF 극성. 프레임 수 2,056~2,060개", T({ x: 0.6, y: 3.65, w: 6.6, h: 0.3, fontSize: 12, color: C.accent5, objectName: "data-note" }));
  stat(s, 0.6, 4.25, 2.0, "773 µs", "프레임 주기\n(1,294 Hz)", C.text1);
  stat(s, 2.9, 4.25, 2.0, "0.48°", "프레임당 최대 회전\n(09-22 16:42:44)", C.accent1);
  stat(s, 5.2, 4.25, 2.0, "≈ 5 px", "프레임당 센서 모서리 이동\n(반지름 600 px)", C.accent2);
  s.addText("→ 한 프레임만 어긋나도 모서리가 5 px 틀어진다", T({ x: 0.6, y: 5.95, w: 6.6, h: 0.4, fontSize: 15, bold: true, color: C.text1, objectName: "data-takeaway" }));

  const names = Object.keys(THETA.series);
  s.addChart(pres.ChartType.line, names.map((n) => ({ name: n, labels: THETA.labels, values: THETA.series[n] })), Object.assign({
    x: 7.55, y: 1.75, w: 5.2, h: 4.75,
    chartColors: [HEX.accent5, HEX.accent2, HEX.accent1],
    lineSize: 2.25, lineDataSymbol: "none",
    showTitle: true, title: "추정 회전각 θ [°]  (가로: 시간 s)", titleFontSize: 13, titleColor: HEX.dk1,
    catAxisLabelFrequency: 10, catAxisLabelRotate: 0, catAxisCrossesAt: "min", catAxisMajorTickMark: "none", catAxisLabelColor: HEX.accent5, catAxisLabelFontSize: 11,
    valAxisLabelColor: HEX.accent5, valAxisLabelFontSize: 11, valAxisMinVal: -400, valAxisMaxVal: 400, valAxisMajorUnit: 200,
    valGridLine: { color: "E3E8EF", size: 0.75 }, catGridLine: { style: "none" },
    showLegend: true, legendPos: "b", legendFontSize: 11, legendColor: HEX.dk1,
    objectName: "theta-chart",
  }, chartText));
  s.addNotes("주최측이 준 녹화 세 개를 모두 분석했습니다. 각각 약 1.59초 동안 7천5백만에서 8천8백만 개의 이벤트가 있고, 평균 입력률은 초당 4천7백만에서 5천5백만 이벤트입니다. 하나는 좌우로 움직이고, 두 개는 센서가 광축을 중심으로 크게 도는 롤입니다. 가장 빠른 롤은 초당 619도, 한 프레임에 0.48도를 돕니다. 이때 센서 모서리는 프레임마다 약 5픽셀 움직이므로, 방향값은 프레임마다, 즉 1.3킬로헤르츠로 정확히 바꿔야 합니다.");
}

// 4 ---------------------------------------------------------------- architecture
{
  const s = content("설계", "03 · 시스템 구조", "디코더 → 프레임 동기 방향값 → 3곱셈 매퍼");
  const row = 3.75, bh = 1.25;
  const blocks = [
    [0.6, 1.9, "DELTA 패킷", "32 bit, valid/ready"],
    [2.95, 2.45, "패킷 디코더", "패킷 → 이벤트 (x, y, 극성)\n새 프레임은 매퍼가 빌 때 수락"],
    [5.85, 2.55, "3곱셈 회전 매퍼", "4단 파이프라인\n범위 검사·drop 카운트"],
    [8.85, 2.0, "메모리 쓰기", "23 bit 주소\n+ 극성·프레임"],
  ];
  blocks.forEach(([x, w, h1, h2]) => {
    outlineBox(s, x, row, w, bh, C.accent5, { name: "block" });
    s.addText(h1, T({ x: x + 0.12, y: row + 0.14, w: w - 0.24, h: 0.38, fontSize: 15, bold: true, align: "center", objectName: nm("block-title") }));
    s.addText(h2, T({ x: x + 0.12, y: row + 0.55, w: w - 0.24, h: 0.62, fontSize: 11.5, color: C.accent5, align: "center", objectName: nm("block-body") }));
  });
  outlineBox(s, 11.2, row, 1.53, bh, C.accent6, { dash: "dash", name: "sram" });
  s.addText("외부 SRAM\n(코어 밖)", T({ x: 11.25, y: row + 0.3, w: 1.43, h: 0.7, fontSize: 12, color: C.accent5, align: "center", objectName: "sram-label" }));
  arrow(s, 2.5, row + bh / 2, 2.95, row + bh / 2);
  arrow(s, 5.4, row + bh / 2, 5.85, row + bh / 2);
  arrow(s, 8.4, row + bh / 2, 8.85, row + bh / 2);
  arrow(s, 10.85, row + bh / 2, 11.2, row + bh / 2);

  // orientation path
  const top = 1.75, th = 1.15;
  outlineBox(s, 2.95, top, 2.45, th, C.accent6, { dash: "dash", name: "host" });
  s.addText("방향 공급원 (칩 밖)", T({ x: 3.05, y: top + 0.14, w: 2.25, h: 0.36, fontSize: 13.5, bold: true, align: "center", objectName: "host-title" }));
  s.addText("IMU·짐벌 또는 추정기\nframe_start를 보고 cfg_wr로 다음 값", T({ x: 3.05, y: top + 0.52, w: 2.25, h: 0.58, fontSize: 11, color: C.accent5, align: "center", objectName: "host-body" }));
  s.addShape(S.roundRect, { x: 5.85, y: top, w: 2.55, h: th, rectRadius: 0.06, fill: { color: C.accent1, transparency: 90 }, line: { color: C.accent1, width: 2 }, objectName: "sync-block" });
  s.addText("프레임 동기 방향 레지스터", T({ x: 5.95, y: top + 0.14, w: 2.35, h: 0.36, fontSize: 13.5, bold: true, color: C.accent1, align: "center", objectName: "sync-title" }));
  s.addText("프레임 태그 비교 → 첫 COLUMN에서 교체\nmiss·late 카운터", T({ x: 5.95, y: top + 0.52, w: 2.35, h: 0.58, fontSize: 11, color: C.text1, align: "center", objectName: "sync-body" }));
  s.addText("NEW", T({ x: 7.75, y: top - 0.32, w: 0.65, h: 0.28, fontSize: 11, bold: true, color: C.accent1, align: "right", objectName: "sync-new" }));
  arrow(s, 5.4, top + 0.42, 5.85, top + 0.42, C.accent1);
  arrow(s, 7.12, top + th, 7.12, row, C.accent1);
  s.addText("cos·sin·X0·Y0", T({ x: 7.2, y: top + th + 0.25, w: 1.6, h: 0.28, fontSize: 10.5, color: C.accent1, objectName: "cfg-to-mapper" }));
  arrow(s, 4.6, row, 6.2, top + th, C.accent2, { dash: "dash" });
  s.addText("frame_start", T({ x: 5.55, y: row - 0.5, w: 1.3, h: 0.28, fontSize: 10.5, color: C.accent2, objectName: "fs-label" }));

  // backpressure
  arrow(s, 10.85, row + bh + 0.35, 0.95, row + bh + 0.35, C.accent4, { width: 1.25 });
  s.addText("mem_ready = 0 → 모든 단이 함께 정지 → pkt_ready = 0  (이벤트 손실 없음)", T({ x: 1.0, y: row + bh + 0.42, w: 9.8, h: 0.3, fontSize: 11.5, color: C.accent4, objectName: "bp-label" }));

  const chips = [["1 event/cycle", "매퍼 처리율"], ["4 cycle", "매퍼 지연"], ["5종 카운터", "패킷·이벤트·drop·miss·late"]];
  chips.forEach(([v, l], i) => {
    const x = 0.6 + i * 4.1;
    s.addText([{ text: v + "  ", options: { bold: true, color: C.text1 } }, { text: l, options: { color: C.accent5 } }], T({ x, y: 6.35, w: 3.9, h: 0.35, fontSize: 13, objectName: nm("arch-chip") }));
  });
  s.addNotes("전체 구조입니다. 패킷 디코더가 DELTA 패킷을 개별 이벤트로 풀고, 3곱셈 매퍼가 world 좌표로 바꿔 메모리 쓰기 주소를 냅니다. 저희가 새로 넣은 블록은 위쪽 가운데의 프레임 동기 방향 레지스터입니다. 칩 밖의 방향 공급원이 프레임 번호를 붙여 방향값을 쓰면, 디코더가 그 프레임의 첫 COLUMN을 받는 순간 값이 바뀝니다. 이때 이전 프레임 이벤트가 매퍼에 남아 있으면 디코더가 잠깐 기다립니다. 메모리가 멈추면 모든 단이 함께 멈춰 이벤트를 잃지 않습니다.");
}

// 5 ---------------------------------------------------------------- decoder + throughput
{
  const s = content("설계", "04 · 패킷 디코딩과 처리율", "디코더 포함 실측 처리율 150 MEvents/s");
  const kinds = [
    ["COLUMN", "열 주소·프레임 번호·mirror 문맥 갱신", C.accent5],
    ["SGROUP", "한 열의 8행 그룹: OFF 마스크 → ON 마스크", C.accent2],
    ["MGROUP", "두 행 그룹(±offset), 마스크 2개", C.accent1],
    ["TIMESTAMP · FRAME_END", "메타데이터, 이벤트 없음", C.accent6],
  ];
  kinds.forEach(([k, d, col], i) => {
    const y = 1.85 + i * 0.72;
    s.addShape(S.roundRect, { x: 0.6, y, w: 2.45, h: 0.48, rectRadius: 0.08, fill: { color: col, transparency: 82 }, line: { color: col, width: 1 }, objectName: nm("pkt-tag") });
    s.addText(k, T({ x: 0.6, y, w: 2.45, h: 0.48, fontSize: 12.5, bold: true, align: "center", valign: "middle", objectName: nm("pkt-name") }));
    s.addText(d, T({ x: 3.25, y: y + 0.06, w: 3.4, h: 0.42, fontSize: 13, color: C.text1, valign: "middle", objectName: nm("pkt-desc") }));
  });
  panel(s, 0.6, 4.85, 6.05, 1.55, C.background2, "formula-panel");
  s.addText([
    { text: "패킷 1개 = 1 cycle, 이벤트 1개 = 1 cycle", options: { bold: true, breakLine: true } },
    { text: "처리율 = 200 MHz × E / (P + E)", options: { breakLine: true } },
    { text: "공식 녹화 전체(약 2.5억 이벤트)를 RTL로 실행해 측정", options: { fontSize: 12, color: C.accent5 } },
  ], T({ x: 0.85, y: 5.0, w: 5.6, h: 1.3, fontSize: 15, objectName: "tp-formula" }));

  const cats = ["09-15 좌우", "09-22 롤 −324°", "09-22 롤 +374°"];
  s.addChart(pres.ChartType.bar, [
    { name: "평균 입력률", labels: cats, values: [54.6, 47.4, 55.5] },
    { name: "가장 바쁜 프레임의 입력률", labels: cats, values: [112.1, 104.3, 110.2] },
    { name: "처리율 (디코더 포함)", labels: cats, values: [152.4, 150.4, 152.0] },
  ], Object.assign({
    x: 7.0, y: 1.75, w: 5.73, h: 3.85, barDir: "col", barGapWidthPct: 60,
    chartColors: [HEX.accent6, HEX.accent4, HEX.accent2],
    showValue: true, dataLabelPosition: "outEnd", dataLabelFontSize: 10.5, dataLabelColor: HEX.dk1, dataLabelFormatCode: "0.0",
    showTitle: true, title: "MEvents/s @ 200 MHz", titleFontSize: 13, titleColor: HEX.dk1,
    catAxisLabelColor: HEX.accent5, catAxisLabelFontSize: 11, valAxisLabelColor: HEX.accent5, valAxisLabelFontSize: 10.5,
    valAxisMinVal: 0, valAxisMaxVal: 200, valAxisMajorUnit: 50,
    valGridLine: { color: "E3E8EF", size: 0.75 }, catGridLine: { style: "none" },
    showLegend: true, legendPos: "b", legendFontSize: 11, legendColor: HEX.dk1,
    objectName: "throughput-chart",
  }, chartText));
  stat(s, 7.0, 5.75, 2.6, "2.8×", "평균 입력률 대비 처리 여유", C.accent2, { size: 30, vh: 0.55, lh: 0.35 });
  stat(s, 9.9, 5.75, 2.83, "71%", "가장 바쁜 프레임이 쓰는\n프레임 주기 비율", C.accent4, { size: 30, vh: 0.55, lh: 0.55 });
  s.addNotes("디코더는 COLUMN 패킷으로 열과 프레임 문맥을 갱신하고, 그룹 패킷의 마스크를 한 비트씩 꺼내 이벤트로 만듭니다. 패킷과 이벤트가 각각 한 사이클씩 들기 때문에, 공식 녹화 전체를 RTL로 돌려 측정한 처리율은 초당 1억 5천만 이벤트입니다. 평균 입력률보다 2.8배 빠르고, 가장 바쁜 프레임도 프레임 주기의 71%만 씁니다. 초안의 3.6배는 매퍼만 본 값이었습니다.");
}

// 6 ---------------------------------------------------------------- datapath
{
  const s = content("설계", "05 · 좌표 변환 데이터패스", "곱셈기 3개로 회전, 결과는 모델과 비트 일치");
  panel(s, 0.6, 1.8, 5.5, 3.6, C.background2, "eq-panel");
  s.addText([
    { text: "u = x − 480,   v = y − 360", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "p = c · (u + v)", options: { breakLine: true, bold: true } },
    { text: "q = (s − c) · u", options: { breakLine: true, bold: true } },
    { text: "r = (s + c) · v", options: { breakLine: true, bold: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "X = X0 + ((p − r + 2" }, { text: "13", options: { superscript: true } }, { text: ") >>> 14)", options: { breakLine: true } },
    { text: "Y = Y0 + ((p + q + 2" }, { text: "13", options: { superscript: true } }, { text: ") >>> 14)", options: { breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 8 } },
    { text: "c = cos θ, s = sin θ : signed Q1.14", options: { fontSize: 12.5, color: C.accent5 } },
  ], T({ x: 0.9, y: 2.0, w: 5.0, h: 3.3, fontSize: 17, objectName: "equations" }));

  const stages = [["S1", "중심 이동\n설정값 캡처"], ["S2", "곱셈 3개\np, q, r"], ["S3", "x′ = p − r\ny′ = p + q"], ["S4", "반올림·중심 더하기\n범위 검사"]];
  stages.forEach(([k, d], i) => {
    const x = 6.55 + i * 1.57;
    outlineBox(s, x, 1.8, 1.4, 1.6, i === 1 ? C.accent2 : C.accent5, { name: "stage" });
    s.addText(k, T({ x, y: 1.92, w: 1.4, h: 0.4, fontSize: 16, bold: true, color: i === 1 ? C.accent2 : C.text1, align: "center", objectName: nm("stage-k") }));
    s.addText(d, T({ x: x + 0.05, y: 2.4, w: 1.3, h: 0.9, fontSize: 11.5, color: C.accent5, align: "center", objectName: nm("stage-d") }));
    if (i < 3) arrow(s, x + 1.4, 2.6, x + 1.57, 2.6);
  });
  s.addText("매 사이클 1 이벤트, mem_ready가 막히면 네 단이 함께 정지", T({ x: 6.55, y: 3.55, w: 6.18, h: 0.3, fontSize: 12, color: C.accent5, objectName: "pipe-note" }));
  stat(s, 6.55, 4.15, 1.9, "4 → 3", "곱셈기 수 (−25%)", C.accent2);
  stat(s, 8.6, 4.15, 2.0, "반 LSB", "더한 뒤 시프트하는\n대칭 반올림", C.text1);
  stat(s, 10.75, 4.15, 1.98, "drop", "world 밖 이벤트는\n쓰지 않고 카운트", C.accent4);
  panel(s, 0.6, 5.65, 12.13, 0.95, C.background2, "model-panel");
  s.addText([
    { text: "비트 단위 파이썬 모델", options: { bold: true } },
    { text: "  같은 정수식으로 만든 모델을 모든 검증의 기준으로 사용 — 공식 녹화 3개, 2억 5,019만 이벤트에서 RTL 출력과 완전히 일치", options: { color: C.accent5 } },
  ], T({ x: 0.85, y: 5.8, w: 11.7, h: 0.65, fontSize: 14, valign: "middle", objectName: "model-note" }));
  s.addNotes("좌표 변환은 곱셈기 세 개로 회전을 계산해, 일반적인 네 곱셈보다 곱셈기가 25% 적습니다. 계수는 Q1.14 고정소수점이고 반 LSB를 더해 대칭으로 반올림합니다. 네 단 파이프라인으로 매 사이클 이벤트 하나를 받고, world 밖 이벤트는 쓰지 않고 셉니다. 같은 정수식의 비트 단위 파이썬 모델을 모든 검증의 기준으로 썼습니다.");
}

// 7 ---------------------------------------------------------------- orientation estimation
{
  const s = content("설계", "06 · 방향값 공급", "IMU가 없는 데이터에서 프레임별 방향을 추정");
  const steps = [
    ["이벤트 이미지", "4프레임 구간(활동이 적으면 최대 16프레임)의 이벤트를 영상으로 누적"],
    ["지도에 정렬", "지금까지 만든 world map에 ECC로 정렬해 θ, X0, Y0를 구함"],
    ["레지스터 값", "cos·sin은 Q1.14, 중심은 정수로 양자화해 프레임별 표로 저장"],
    ["RTL에 쓰기", "프레임 N용 값을 쓰기 포트로 전달. 실제 시스템에서는 IMU·짐벌이 담당"],
  ];
  steps.forEach(([h, d], i) => {
    const y = 1.85 + i * 1.12;
    numberDot(s, 0.6, y + 0.05, i + 1, C.accent2);
    s.addText(h, T({ x: 1.2, y, w: 5.3, h: 0.38, fontSize: 16, bold: true, objectName: nm("est-title") }));
    s.addText(d, T({ x: 1.2, y: y + 0.4, w: 5.3, h: 0.6, fontSize: 13, color: C.accent5, objectName: nm("est-body") }));
    if (i < 3) arrow(s, 0.81, y + 0.52, 0.81, y + 1.12, C.accent6, { width: 1.25 });
  });
  s.addImage({ path: IMG("roll44_pose.png"), x: 6.95, y: 1.7, w: 5.0, h: 4.375, altText: "09-22 16:42:44의 추정 회전각, world 중심, 구간-지도 상관", objectName: "pose-plot" });
  s.addText("09-22 16:42:44: 추정 θ, world 중심, 정렬 상관(초록: 보정, 회색: 무보정)", T({ x: 6.95, y: 6.1, w: 5.78, h: 0.3, fontSize: 10.5, color: C.accent5, objectName: "pose-caption" }));
  panel(s, 0.6, 6.25, 6.0, 0.55, C.background2, "synthetic-panel");
  s.addText([
    { text: "정답을 아는 합성 롤", options: { bold: true } },
    { text: "  회전 오차 RMS 0.027°, 모서리 오차 RMS 0.58 px", options: { color: C.accent5 } },
  ], T({ x: 0.8, y: 6.3, w: 5.7, h: 0.45, fontSize: 13, valign: "middle", objectName: "synthetic-note" }));
  s.addNotes("그런데 DELTA 데이터에는 IMU 정보가 없어서, RTL에 넣을 방향값이 어디서 오는지 정해져 있지 않습니다. 그래서 데이터에서 직접 추정했습니다. 4프레임 구간의 이벤트를 영상으로 모아 지금까지 만든 world map에 정렬하고, 회전각과 world 중심을 구해 레지스터 값으로 양자화합니다. 정답을 아는 합성 롤에서 회전 오차는 RMS 0.027도, 모서리 오차는 0.58픽셀이었습니다. 실제 시스템에서는 IMU나 짐벌 엔코더가 이 역할을 맡습니다.");
}

// 8 ---------------------------------------------------------------- roll result
{
  const s = content("결과", "07 · 결과: 롤 녹화", "374° 롤을 한 장의 world map으로");
  s.addImage({ path: IMG("roll44_raw_vs_world.jpg"), x: 0.6, y: 1.75, w: 8.6, h: 3.625, altText: "보정 없는 센서 좌표 누적과 RTL 출력 world map 비교", objectName: "roll-image" });
  s.addText("보정 없음: 센서 좌표 그대로 누적", T({ x: 0.6, y: 5.5, w: 4.8, h: 0.3, fontSize: 12.5, color: C.accent5, objectName: "roll-left-label" }));
  s.addText("방향 보정: RTL 출력으로 그린 world map", T({ x: 5.4, y: 5.5, w: 3.8, h: 0.3, fontSize: 12.5, color: C.accent5, objectName: "roll-right-label" }));
  stat(s, 9.7, 1.75, 3.03, "88,075,183", "출력 이벤트, 파이썬 모델과 비트 일치", C.text1, { size: 26 });
  stat(s, 9.7, 3.15, 3.03, "0.61", "구간-지도 상관 (보정 없음 0.13)", C.accent3, { size: 30 });
  stat(s, 9.7, 4.55, 3.03, "619°/s", "최고 회전 속도, 1.59초 동안 +374°", C.accent1, { size: 30 });
  panel(s, 0.6, 6.0, 12.13, 0.7, C.background2, "roll2-panel");
  s.addText([
    { text: "반대 방향 롤 (09-22 16:42:32, −324°)", options: { bold: true } },
    { text: "  상관 0.56 (보정 없음 0.12), 출력 75,340,609개 비트 일치", options: { color: C.accent5 } },
  ], T({ x: 0.85, y: 6.1, w: 11.7, h: 0.5, fontSize: 14, valign: "middle", objectName: "roll2-note" }));
  s.addNotes("결과입니다. 왼쪽은 센서 좌표를 그대로 누적한 것으로, 회전 때문에 소용돌이처럼 번졌습니다. 오른쪽은 방향값을 적용한 RTL 출력으로, 374도를 돈 녹화가 한 장의 장면으로 정렬됩니다. 8천8백만 개 출력이 모두 모델과 비트 단위로 일치했습니다. 구간별 이벤트를 지도와 비교한 상관도 보정 전 0.13에서 0.61로 올랐습니다. 반대 방향으로 돈 다른 녹화도 같은 결과를 보였습니다.");
}

// 9 ---------------------------------------------------------------- pan result
{
  const s = content("결과", "08 · 결과: 좌우 이동 녹화", "좌우 이동은 1,735 px 파노라마로");
  s.addImage({ path: IMG("pan_raw_vs_world.jpg"), x: 0.6, y: 1.8, w: 12.13, h: 2.572, altText: "09-15 녹화의 보정 없는 누적과 world map 파노라마", objectName: "pan-image" });
  s.addText("보정 없음", T({ x: 0.6, y: 4.5, w: 3.2, h: 0.3, fontSize: 12.5, color: C.accent5, objectName: "pan-left-label" }));
  s.addText("방향 보정: RTL 출력 world map (world 중심이 가로로 1,735 px 이동)", T({ x: 3.85, y: 4.5, w: 8.88, h: 0.3, fontSize: 12.5, color: C.accent5, objectName: "pan-right-label" }));
  stat(s, 0.6, 5.1, 3.6, "0.74", "구간-지도 상관 (보정 없음 0.28)", C.accent3, { size: 32 });
  stat(s, 4.85, 5.1, 3.6, "86,778,745", "출력 이벤트, 모델과 비트 일치", C.text1, { size: 28 });
  stat(s, 9.1, 5.1, 3.63, "−2.6~0.2°", "회전은 작고 이동이 주된 변화", C.accent2, { size: 28 });
  s.addNotes("좌우로 움직인 녹화에서는 회전보다 world 중심 이동이 주된 변화입니다. 중심이 가로로 1,735픽셀 이동하면서 넓은 파노라마가 만들어졌고, 상관은 0.28에서 0.74로 올랐습니다. 이 녹화도 8천6백만 개 출력이 모델과 비트 단위로 일치했습니다.");
}

// 10 --------------------------------------------------------------- model decision
{
  const s = content("결과", "09 · 2D 모델 판단", "공식 데이터에는 2D 회전 모델로 충분");
  s.addImage({ path: IMG("yaw_2d.jpg"), x: 0.6, y: 1.75, w: 3.6, h: 1.77, altText: "합성 yaw 30도를 2D 모델로 처리한 world map", objectName: "yaw-2d" });
  s.addText("합성 yaw 30°, 화각 60° — 2D 모델: 주변부 번짐 (상관 0.45)", T({ x: 0.6, y: 3.57, w: 3.6, h: 0.5, fontSize: 11, color: C.accent1, objectName: "yaw-2d-label" }));
  s.addImage({ path: IMG("yaw_homography.jpg"), x: 0.6, y: 4.15, w: 3.6, h: 2.232, altText: "같은 데이터를 회전 모델로 처리한 world map", objectName: "yaw-h" });
  s.addText("같은 데이터, 3축 회전 모델: 0.87~0.90", T({ x: 0.6, y: 6.42, w: 3.6, h: 0.3, fontSize: 11, color: C.accent3, objectName: "yaw-h-label" }));

  s.addChart(pres.ChartType.line, [{ name: "09-15 공식 녹화", labels: ["500", "800", "1,000", "1,600", "2,400", "3,600", "6,000", "12,000"], values: [0.44, 0.56, 0.62, 0.70, 0.73, 0.74, 0.74, 0.74] }], Object.assign({
    x: 4.6, y: 1.75, w: 4.6, h: 3.6,
    chartColors: [HEX.accent2], lineSize: 2.5, lineDataSymbol: "circle", lineDataSymbolSize: 7,
    showValue: true, dataLabelPosition: "t", dataLabelFontSize: 10, dataLabelColor: HEX.dk1, dataLabelFormatCode: "0.00",
    showTitle: true, title: "09-15: 초점거리 f [px]별 구간-지도 상관", titleFontSize: 12.5, titleColor: HEX.dk1,
    catAxisLabelColor: HEX.accent5, catAxisLabelFontSize: 10.5, valAxisLabelColor: HEX.accent5, valAxisLabelFontSize: 10.5,
    valAxisMinVal: 0.4, valAxisMaxVal: 0.8, valAxisMajorUnit: 0.1, valAxisLabelFormatCode: "0.0",
    valGridLine: { color: "E3E8EF", size: 0.75 }, catGridLine: { style: "none" }, showLegend: false,
    objectName: "focal-chart",
  }, chartText));
  s.addText("f → ∞ (원근 없음 = 2D)로 갈수록 좋아짐 → 원근 흔적 없음", T({ x: 4.6, y: 5.45, w: 4.6, h: 0.55, fontSize: 12.5, bold: true, objectName: "focal-note" }));

  panel(s, 9.55, 1.75, 3.18, 4.25, C.background2, "decision-panel");
  s.addText([
    { text: "띠별 가로 이동 (좌 : 중 : 우)", options: { bold: true, breakLine: true } },
    { text: "0.990 : 1.004 : 0.990", options: { fontSize: 17, bold: true, color: C.accent2, breakLine: true } },
    { text: "50° 렌즈로 좌우 회전했다면 가장자리가 약 10% 더 움직여야 함", options: { color: C.accent5, fontSize: 12, breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 9 } },
    { text: "최적 f = 12,600 px", options: { bold: true, breakLine: true } },
    { text: "화각 4.4°에 해당 — 실제 렌즈 값이 아니라 원근이 없다는 뜻", options: { color: C.accent5, fontSize: 12, breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 9 } },
    { text: "방법 검증 (합성 데이터)", options: { bold: true, breakLine: true } },
    { text: "초점거리 탐색이 정답 831 px에서 최대(상관 0.87)", options: { color: C.accent5, fontSize: 12 } },
  ], T({ x: 9.75, y: 1.95, w: 2.8, h: 3.9, fontSize: 13, paraSpaceAfter: 2, objectName: "decision-text" }));
  panel(s, 4.6, 6.1, 8.13, 0.65, C.text2, "verdict-panel");
  s.addText("결론: 하드웨어는 2D 회전 + 중심 이동 유지, 넓은 화각의 큰 yaw는 확장 과제", T({ x: 4.8, y: 6.15, w: 7.8, h: 0.55, fontSize: 14, bold: true, color: C.background1, valign: "middle", objectName: "verdict" }));
  s.addNotes("여기서 2D 회전 모델로 충분한지 확인했습니다. 화각 60도 카메라가 좌우로 30도 도는 합성 데이터에서는 원근 때문에 2D 모델이 주변부를 크게 번지게 했고, 3축 회전 모델로 바꾸면 선명해집니다. 그래서 공식 좌우 이동 녹화에 같은 모델을 적용해 초점거리를 찾아봤더니, 원근이 없는 극한으로 갈수록 결과가 좋아졌습니다. 띠별 이동량도 좌우가 균일했습니다. 공식 데이터에는 원근 흔적이 없으므로 하드웨어는 2D로 유지하고, 넓은 화각 대응은 확장 과제로 남겼습니다.");
}

// 11 --------------------------------------------------------------- problem
{
  const s = content("보완 설계", "10 · 초안의 한계", "초안은 방향값이 바뀌는 순간이 정해지지 않는다");
  const x0 = 2.1, x1 = 12.6, mid = (x0 + x1) / 2;
  const rows = [["초안", 2.45], ["보완", 4.05]];
  rows.forEach(([label, y]) => {
    s.addText(label, T({ x: 0.6, y: y - 0.2, w: 1.3, h: 0.4, fontSize: 16, bold: true, valign: "middle", objectName: nm("tl-label") }));
    arrow(s, x0, y, x1, y, C.accent6, { width: 1.25, noHead: true });
  });
  s.addShape(S.line, { x: mid, y: 1.8, w: 0, h: 2.75, line: { color: C.text1, width: 1, dashType: "dash" }, objectName: "frame-boundary" });
  s.addText("프레임 N", T({ x: x0, y: 1.8, w: 2.0, h: 0.3, fontSize: 12, color: C.accent5, objectName: "fn-label" }));
  s.addText("프레임 N+1 (첫 COLUMN)", T({ x: mid + 0.1, y: 1.8, w: 3.0, h: 0.3, fontSize: 12, color: C.accent5, objectName: "fn1-label" }));
  const nTicks = 26, writeAt = x0 + (mid - x0) * 0.55;
  for (let i = 0; i < nTicks; i++) {
    const x = x0 + 0.15 + i * ((x1 - x0 - 0.3) / (nTicks - 1));
    const afterBoundary = x > mid;
    const draftNew = x > writeAt;
    s.addShape(S.rect, { x: x - 0.04, y: 2.45 - 0.2, w: 0.08, h: 0.4, fill: { color: draftNew ? C.accent1 : C.accent2 }, line: { color: draftNew ? C.accent1 : C.accent2, width: 0.25 }, objectName: nm("tick-draft") });
    s.addShape(S.rect, { x: x - 0.04, y: 4.05 - 0.2, w: 0.08, h: 0.4, fill: { color: afterBoundary ? C.accent1 : C.accent2 }, line: { color: afterBoundary ? C.accent1 : C.accent2, width: 0.25 }, objectName: nm("tick-fixed") });
  }
  arrow(s, writeAt, 1.75, writeAt, 2.2, C.accent4, { width: 2 });
  s.addText("호스트가 N+1용 값을 씀", T({ x: writeAt - 2.6, y: 1.72, w: 2.5, h: 0.3, fontSize: 11.5, color: C.accent4, align: "right", objectName: "write-label" }));
  s.addShape(S.roundRect, { x: writeAt, y: 2.75, w: mid - writeAt, h: 0.36, rectRadius: 0.05, fill: { color: C.accent4, transparency: 80 }, line: { color: C.accent4, width: 1 }, objectName: "wrong-span" });
  s.addText("N 프레임인데 새 값으로 변환", T({ x: writeAt, y: 2.75, w: mid - writeAt, h: 0.36, fontSize: 11, bold: true, color: C.text1, align: "center", valign: "middle", objectName: "wrong-label" }));
  s.addText([{ text: "■ ", options: { color: C.accent2 } }, { text: "프레임 N 방향값   " }, { text: "■ ", options: { color: C.accent1 } }, { text: "프레임 N+1 방향값" }], T({ x: 2.1, y: 4.45, w: 6.0, h: 0.3, fontSize: 11.5, color: C.accent5, objectName: "tick-legend" }));

  const cards = [
    ["결과가 쓰기 시점에 좌우", "cfg 포트를 이벤트마다 그대로 읽어서, 같은 입력도 호스트 타이밍에 따라 출력이 달라짐"],
    ["한 프레임 = 모서리 5 px", "롤 최고 0.48°/프레임. 경계가 어긋난 이벤트는 그만큼 다른 주소에 기록"],
    ["누락·지연을 알 수 없음", "값이 늦거나 빠져도, 데이터 프레임이 빠져도 칩에서 관측할 방법이 없음"],
  ];
  cards.forEach(([h, d], i) => {
    const x = 0.6 + i * 4.1;
    panel(s, x, 5.0, 3.93, 1.5, C.background2, "problem-card");
    s.addText(h, T({ x: x + 0.22, y: 5.15, w: 3.5, h: 0.4, fontSize: 15, bold: true, objectName: nm("problem-title") }));
    s.addText(d, T({ x: x + 0.22, y: 5.6, w: 3.5, h: 1.05, fontSize: 12.5, color: C.accent5, objectName: nm("problem-body") }));
  });
  s.addNotes("검증 과정에서 초안의 구조적인 한계를 찾았습니다. 초안은 방향값 입력 포트를 이벤트마다 그대로 읽습니다. 호스트가 프레임 중간에 값을 바꾸면 그 뒤 이벤트부터 새 값이 적용되어, 같은 입력도 쓰기 시점에 따라 결과가 달라집니다. 롤에서는 한 프레임만 어긋나도 모서리가 5픽셀 틀어집니다. 또 값이 늦거나 빠져도 칩은 그 사실을 알 수 없습니다. 아래 줄처럼, 방향값은 프레임 경계에서 정확히 바뀌어야 합니다.");
}

// 12 --------------------------------------------------------------- solution
{
  const s = content("보완 설계", "11 · 보완 설계: 프레임 동기 방향 레지스터", "프레임 태그로 정확한 경계에서 교체");
  const bx = (x, y, w, h, t1, t2, col) => {
    outlineBox(s, x, y, w, h, col || C.accent5, { name: "sync-part" });
    s.addText(t1, T({ x: x + 0.1, y: y + 0.1, w: w - 0.2, h: 0.36, fontSize: 13.5, bold: true, align: "center", color: col || C.text1, objectName: nm("sync-part-title") }));
    if (t2) s.addText(t2, T({ x: x + 0.1, y: y + 0.48, w: w - 0.2, h: h - 0.55, fontSize: 11, color: C.accent5, align: "center", objectName: nm("sync-part-body") }));
  };
  bx(0.6, 1.85, 2.3, 1.15, "쓰기 포트", "태그 N, cos, sin, X0, Y0\n(ready 항상 1)");
  bx(3.4, 1.85, 2.3, 1.15, "대기 레지스터", "pending + 태그", C.accent2);
  bx(3.4, 3.65, 2.3, 1.15, "적용 레지스터", "active → 매퍼", C.accent1);
  bx(0.6, 3.65, 2.3, 1.15, "디코더", "새 프레임 F의\n첫 COLUMN = frame_start");
  arrow(s, 2.9, 2.42, 3.4, 2.42);
  arrow(s, 4.55, 3.0, 4.55, 3.65, C.accent1, { width: 2 });
  s.addText("태그 비교", T({ x: 4.65, y: 3.15, w: 1.2, h: 0.3, fontSize: 11, color: C.accent1, objectName: "compare-label" }));
  arrow(s, 2.9, 4.22, 3.4, 4.22, C.accent2);
  bx(0.6, 5.3, 5.1, 1.2, "호스트에 알림", "frame_start · frame_id (다음 값을 쓸 시점)\ncfg_active_frame · miss · late 카운터");
  arrow(s, 1.75, 4.8, 1.75, 5.3, C.accent5);
  arrow(s, 4.55, 4.8, 4.55, 5.3, C.accent5);

  const hdr = (t) => ({ text: t, options: { bold: true, color: C.background1, fill: { color: C.text2 }, fontSize: 13, valign: "middle" } });
  const cell = (t, o = {}) => ({ text: t, options: Object.assign({ fontSize: 13, color: C.text1, valign: "middle" }, o) });
  s.addTable([
    [hdr("프레임 F 시작 때 대기 값"), hdr("동작")],
    [cell("태그 = F"), cell("적용 (정시)", { color: C.accent3, bold: true })],
    [cell("태그 < F (지난 값)"), cell("적용, late +1")],
    [cell("태그 > F (미래 값)"), cell("기다림, miss +1")],
    [cell("없음"), cell("miss +1, 이전 값 유지")],
  ], { x: 6.3, y: 1.85, w: 6.43, colW: [3.2, 3.23], rowH: 0.45, border: { type: "solid", pt: 0.75, color: HEX.accent6 }, fill: { color: C.background1 }, margin: [0.04, 0.1, 0.04, 0.1], fontFace: "Malgun Gothic", objectName: "rule-table" });
  s.addText("태그는 8 bit, 256 모듈러 비교(±127프레임)", T({ x: 6.3, y: 4.2, w: 6.43, h: 0.3, fontSize: 11.5, color: C.accent5, objectName: "rule-note" }));
  panel(s, 6.3, 4.7, 6.43, 1.8, C.background2, "policy-panel");
  s.addText([
    { text: "reset 후 첫 프레임", options: { bold: true } },
    { text: "은 태그와 무관하게 적용 — 호스트가 센서 프레임 번호를 몰라도 됨", options: { color: C.accent5, breakLine: true } },
    { text: "새 쓰기는 대기 값을 덮어씀", options: { bold: true } },
    { text: " — 처음엔 쓰기를 막았는데, 지연 호스트 시험에서 2,055프레임 중 1개만 정시로 남고 나머지가 한 칸씩 밀려 고침", options: { color: C.accent5 } },
  ], T({ x: 6.5, y: 4.85, w: 6.05, h: 1.55, fontSize: 13, paraSpaceAfter: 6, objectName: "policy-text" }));
  s.addNotes("그래서 프레임 동기 방향 레지스터를 추가했습니다. 호스트는 방향값에 적용할 프레임 번호를 태그로 붙여 씁니다. 값은 대기 레지스터에 있다가, 디코더가 새 프레임의 첫 COLUMN을 받는 사이클에 태그를 비교해 적용 레지스터로 넘어갑니다. 태그가 맞으면 정시 적용, 지났으면 적용하고 late를 세고, 미래 값이면 기다리며 miss를 셉니다. 처음에는 값이 대기 중일 때 새 쓰기를 막았는데, 지연 시험에서 한 프레임씩 계속 밀리는 문제를 발견해 새 값이 덮어쓰도록 고쳤습니다.");
}

// 13 --------------------------------------------------------------- verification
{
  const s = content("보완 설계", "12 · 검증", "공식 녹화 전체에서 출력 비트 일치, miss 0");
  const tiles = [
    ["2억 5,019만", "이벤트, RTL 출력 = 모델\n(공식 녹화 3개 전체)", C.text1],
    ["6,172", "프레임 시작\nmiss 0 · late 1(데이터 끊김)", C.accent2],
    ["9 / 9", "결함 주입 모두 검출\n(적용 규칙 5 + 대기 조건 4)", C.accent3],
    ["PASS", "지시형 TB 17프레임\n(Icarus · Verilator)", C.accent3],
  ];
  tiles.forEach(([v, l, col], i) => {
    const x = 0.6 + i * 3.08;
    panel(s, x, 1.8, 2.88, 1.75, C.background2, "verify-tile");
    s.addText(v, T({ x: x + 0.2, y: 1.92, w: 2.5, h: 0.65, fontSize: 28, bold: true, color: col, valign: "bottom", objectName: nm("tile-value") }));
    s.addText(l, T({ x: x + 0.2, y: 2.65, w: 2.55, h: 0.8, fontSize: 12, color: C.accent5, objectName: nm("tile-label") }));
  });
  const hdr = (t) => ({ text: t, options: { bold: true, color: C.background1, fill: { color: C.text2 }, fontSize: 12.5, valign: "middle" } });
  const cell = (t, o = {}) => ({ text: t, options: Object.assign({ fontSize: 12.5, color: C.text1, valign: "middle" }, o) });
  s.addText("스트레스 시험 (09-22 16:42:44, 2,055프레임) — 모든 경우 정책 오류 0, 출력 비트 일치", T({ x: 0.6, y: 3.85, w: 7.6, h: 0.32, fontSize: 13, bold: true, objectName: "stress-title" }));
  s.addTable([
    [hdr("조건"), hdr("miss / late"), hdr("정시 적용"), hdr("최대 지체")],
    [cell("50프레임마다 값 누락"), cell("41 / 1"), cell("2,013 (98%)"), cell("1프레임")],
    [cell("호스트 지연 20,000 cycle + 10% stall"), cell("21 / 255*"), cell("1,666 (81%)"), cell("7프레임")],
    [cell("호스트 지연 50,000 cycle + 10% stall"), cell("50 / 255*"), cell("1,403 (68%)"), cell("18프레임")],
  ], { x: 0.6, y: 4.25, w: 7.6, colW: [3.4, 1.35, 1.6, 1.25], rowH: 0.42, border: { type: "solid", pt: 0.75, color: HEX.accent6 }, fill: { color: C.background1 }, margin: [0.04, 0.08, 0.04, 0.08], fontFace: "Malgun Gothic", objectName: "stress-table" });
  s.addText("* 8 bit 포화. 시험은 패킷을 쉬지 않고 넣어 시간을 압축함(실제 프레임 간격은 약 15만 cycle)", T({ x: 0.6, y: 6.05, w: 7.6, h: 0.5, fontSize: 10.5, color: C.accent5, objectName: "stress-note" }));
  panel(s, 8.6, 3.85, 4.13, 2.7, C.background2, "gap-panel");
  s.addText([
    { text: "late 1건 = 데이터 끊김 검출", options: { bold: true, breakLine: true } },
    { text: "09-22 16:42:44에는 frame 593이 통째로 없음(COLUMN·FRAME_END·TIMESTAMP 모두). 블록은 593용 값을 594에 적용하고 late로 보고", options: { color: C.accent5, fontSize: 12.5, breakLine: true } },
    { text: " ", options: { breakLine: true, fontSize: 6 } },
    { text: "초안은 이런 끊김을 알 수 없음", options: { bold: true, color: C.accent1, fontSize: 13 } },
  ], T({ x: 8.8, y: 4.0, w: 3.75, h: 2.45, fontSize: 14, objectName: "gap-text" }));
  s.addNotes("검증 결과입니다. 공식 녹화 세 개, 2억 5천만 이벤트 전체에서 RTL 출력이 모델과 비트 단위로 일치했고, 6,172번의 프레임 시작에서 miss는 없었습니다. 규칙을 일부러 틀리게 바꾼 결함 아홉 개도 모두 잡았습니다. late 한 건은 데이터에서 frame 593이 통째로 빠진 곳으로, 블록이 끊김을 검출한 것입니다. 호스트가 늦거나 값을 빠뜨려도 정책 오류는 없었고, 다음 값이 오면 바로 정시로 돌아왔습니다.");
}

// 14 --------------------------------------------------------------- area reduction
{
  const s = content("보완 설계", "13 · 면적 되찾기", "매퍼가 빌 때만 프레임을 넘겨 101 bit 절약");
  // pipeline: which stages still read the orientation
  outlineBox(s, 0.6, 2.35, 2.0, 1.3, C.accent5, { name: "dec-box" });
  s.addText("디코더", T({ x: 0.6, y: 2.45, w: 2.0, h: 0.38, fontSize: 15, bold: true, align: "center", objectName: "dec-title" }));
  s.addText("새 프레임 COLUMN은\nbusy = 0일 때 수락", T({ x: 0.65, y: 2.88, w: 1.9, h: 0.7, fontSize: 11, color: C.accent1, align: "center", objectName: "dec-body" }));
  const st = [["S1", "u, v"], ["S2", "p, q, r"], ["S3", "x′, y′"], ["S4", "주소"]];
  st.forEach(([k, d], i) => {
    const x = 3.05 + i * 1.5;
    const col = i < 3 ? C.accent1 : C.accent5;
    s.addShape(S.roundRect, { x, y: 2.35, w: 1.25, h: 1.3, rectRadius: 0.06, fill: { color: i < 3 ? C.accent1 : C.background1, transparency: i < 3 ? 90 : 0 }, line: { color: col, width: 1.25 }, objectName: nm("pipe-stage") });
    s.addText(k, T({ x, y: 2.47, w: 1.25, h: 0.38, fontSize: 15, bold: true, color: col, align: "center", objectName: nm("pipe-k") }));
    s.addText(d, T({ x, y: 2.9, w: 1.25, h: 0.35, fontSize: 11.5, color: C.accent5, align: "center", objectName: nm("pipe-d") }));
    if (i < 3) arrow(s, x + 1.25, 3.0, x + 1.5, 3.0);
  });
  arrow(s, 2.6, 3.0, 3.05, 3.0);
  s.addText("cos·sin 읽음", T({ x: 3.05, y: 3.75, w: 1.6, h: 0.3, fontSize: 11, color: C.accent1, objectName: "read-cs" }));
  s.addText("X0·Y0 읽음", T({ x: 6.05, y: 3.75, w: 1.6, h: 0.3, fontSize: 11, color: C.accent1, objectName: "read-c" }));
  s.addShape(S.line, { x: 3.05, y: 2.15, w: 4.25, h: 0, line: { color: C.accent1, width: 1.25 }, objectName: "busy-bracket" });
  s.addText("busy = 방향값을 아직 읽을 이벤트가 S1~S3에 있음", T({ x: 3.05, y: 1.78, w: 5.5, h: 0.32, fontSize: 12, bold: true, color: C.accent1, objectName: "busy-label" }));

  panel(s, 0.6, 4.3, 4.0, 1.8, C.background2, "before-panel");
  s.addText([
    { text: "프레임 동기판", options: { bold: true, breakLine: true } },
    { text: "이벤트마다 cos·sin·X0·Y0를 단마다 복사해 운반", options: { color: C.accent5, fontSize: 12.5, breakLine: true } },
    { text: "cos·sin 32 bit(S1) + X0·Y0 23 bit × 3단 = 101 bit", options: { color: C.accent5, fontSize: 12.5 } },
  ], T({ x: 0.85, y: 4.45, w: 3.6, h: 1.8, fontSize: 14, objectName: "before-text" }));
  panel(s, 4.85, 4.3, 3.9, 1.8, C.background2, "after-panel");
  s.addText([
    { text: "면적 축소판", options: { bold: true, color: C.accent3, breakLine: true } },
    { text: "매퍼는 적용 레지스터를 바로 읽음. 교체는 S1~S3가 빈 뒤에만 일어나므로 이벤트마다 값이 하나로 정해짐", options: { color: C.accent5, fontSize: 12.5 } },
  ], T({ x: 5.1, y: 4.45, w: 3.5, h: 1.8, fontSize: 14, objectName: "after-text" }));

  stat(s, 9.2, 1.8, 3.53, "−101 bit", "플립플롭 (매퍼의 설정값 복사 제거)", C.accent2, { size: 30, vh: 0.6, lh: 0.35 });
  stat(s, 9.2, 3.0, 3.53, "+9 cycle", "녹화 하나(약 1.16억 cycle)에서 늘어난 대기", C.text1, { size: 30, vh: 0.6, lh: 0.35 });
  stat(s, 9.2, 4.2, 3.53, "9 / 9", "결함 주입 검출 (대기 조건 v1·v2·v3 하나씩 빼기 포함)", C.accent3, { size: 30, vh: 0.6, lh: 0.55 });
  s.addText("공식 녹화 3개 출력 비트 일치, 처리율 150.39 / 151.99 / 152.39 MEv/s 그대로", T({ x: 9.2, y: 5.6, w: 3.53, h: 0.75, fontSize: 12, color: C.accent5, objectName: "area-verify-note" }));
  s.addNotes("보완 블록의 면적도 줄였습니다. 초안 매퍼는 방향값이 도중에 바뀔 수 있어서, 이벤트마다 방향값을 복사해 단마다 들고 갔습니다. 하지만 방향값을 읽는 곳은 1단의 곱셈 입력과 3단의 중심 덧셈뿐입니다. 그래서 1~3단에 이전 프레임 이벤트가 있으면 새 프레임의 첫 COLUMN을 잠깐 기다리게 했고, 복사 레지스터 101비트를 없앴습니다. 실제 대기는 녹화 하나에서 9사이클뿐이었습니다.");
}

// Final server run of the area-reduced RTL (../04_RTL보완/server/results) next
// to the draft's reports (../01_팀원초안/reports): Genus and Innovus 23.14,
// gsclib045, 200 MHz.
const PPA = {
  draft: { synth: 9716.22, cells: 3770, flops: 513, pnr: 9968.958, density: "63.6", setup: "+0.056", hold: "+0.302", power: "0.871", drc: 0, fanout: 49 },
  final: { synth: 10352.682, cells: 3976, flops: 558, pnr: 11572.254, density: "69.3", setup: "+0.028", hold: "+0.009", power: "0.981", drc: 0, fanout: 0 },
};
const POSTSIM = { events: 979607, checks: 3323, annotated: 2962, removal: 361, paths: 13103, draftChecks: 3947 };
const fmt = (v) => Math.round(v).toLocaleString("en-US");
const growth = (a, b) => `+${((a / b - 1) * 100).toFixed(1)}%`;
const SYNTH_GROWTH = growth(PPA.final.synth, PPA.draft.synth);

// 15 --------------------------------------------------------------- PPA
{
  const D = PPA.draft, F = PPA.final;
  const s = content("보완 설계", "14 · 면적·타이밍·전력", `보완 비용: 합성 면적 ${SYNTH_GROWTH}, 200 MHz 타이밍 충족`);
  const hdr = (t) => ({ text: t, options: { bold: true, color: C.background1, fill: { color: C.text2 }, fontSize: 12.5, valign: "middle" } });
  const cell = (t, o = {}) => ({ text: t, options: Object.assign({ fontSize: 12.5, color: C.text1, valign: "middle" }, o) });
  const fin = (t) => cell(t, { bold: true });
  s.addTable([
    [hdr("항목"), hdr("초안"), hdr("최종 (면적 축소판)")],
    [cell("합성 셀 면적"), cell(`${fmt(D.synth)} µm²`), fin(`${fmt(F.synth)} µm² (${SYNTH_GROWTH})`)],
    [cell("셀 · 플립플롭"), cell(`${fmt(D.cells)} · ${D.flops}`), fin(`${fmt(F.cells)} · ${F.flops}`)],
    [cell("배치배선 면적 · 밀도"), cell(`${fmt(D.pnr)} µm² · ${D.density}%`), fin(`${fmt(F.pnr)} µm² · ${F.density}%`)],
    [cell("setup WNS (slow)"), cell(`${D.setup} ns`), fin(`${F.setup} ns`)],
    [cell("hold WNS"), cell(`${D.hold} ns (slow만)`), fin(`${F.hold} ns (fast·slow)`)],
    [cell("전력 (vectorless)"), cell(`${D.power} mW`), fin(`${F.power} mW`)],
    [cell("DRC · 연결 · fanout 위반"), cell(`${D.drc} · 0 · ${D.fanout}`), fin(`${F.drc} · 0 · ${F.fanout}`)],
  ], { x: 0.6, y: 1.8, w: 7.3, colW: [2.45, 2.15, 2.7], rowH: 0.43, border: { type: "solid", pt: 0.75, color: HEX.accent6 }, fill: { color: C.background1 }, margin: [0.04, 0.08, 0.04, 0.08], fontFace: "Malgun Gothic", objectName: "ppa-table" });
  s.addText("대회 서버 Genus·Innovus 23.14, gsclib045, 200 MHz. setup은 slow_vdd1v0 코너, hold는 최종이 fast_vdd1v0와 slow 코너(초안은 slow만)", T({ x: 0.6, y: 5.32, w: 7.3, h: 0.5, fontSize: 11, color: C.accent5, objectName: "ppa-source" }));

  const layout = IMG("layout_final.png");
  if (fs.existsSync(layout)) {
    s.addImage({ path: layout, x: 8.5, y: 1.75, w: 3.95, h: 3.95, altText: "최종 설계의 배치배선 결과(DEF): 셀을 블록별 색으로 표시", objectName: "layout-image" });
  } else {
    outlineBox(s, 8.5, 1.75, 3.95, 3.95, C.accent5, { dash: "dash", name: "layout-missing" });
  }
  // Same colours as render_layout.py BLOCKS / OTHER.
  [["디코더", "FFAA3C", 0.9], ["프레임 동기", "5ADC78", 1.2], ["매퍼", "50A0FF", 0.8], ["기타", "96A0AF", 0.7]].reduce((x, [label, color, w]) => {
    s.addShape(S.rect, { x, y: 5.86, w: 0.16, h: 0.16, fill: { color }, line: { color, width: 0.5 }, objectName: nm("layout-key") });
    s.addText(label, T({ x: x + 0.22, y: 5.8, w: w - 0.22, h: 0.28, fontSize: 10.5, color: C.accent5, objectName: nm("layout-key-label") }));
    return x + w;
  }, 8.5);

  panel(s, 0.6, 6.2, 12.13, 0.58, C.background2, "ppa-note");
  s.addText([
    { text: "면적 비교 기준", options: { bold: true } },
    { text: `  합성은 초안과 같은 설정이라 직접 비교(${SYNTH_GROWTH}, Yosys 추정 +5.8%). 배치배선 면적에는 초안 흐름에 없던 배선 후 최적화와 fast 코너 hold·fanout 수정이 포함됨`, options: { color: C.accent5 } },
  ], T({ x: 0.8, y: 6.24, w: 11.8, h: 0.5, fontSize: 12, valign: "middle", objectName: "ppa-note-text" }));
  s.addNotes(`면적과 타이밍입니다. 최종 설계를 대회 서버에서 합성하고 배치배선했습니다. 초안과 같은 설정으로 합성하면 셀 면적은 ${fmt(D.synth)}에서 ${fmt(F.synth)}제곱마이크로미터로 ${SYNTH_GROWTH.slice(1)} 늘었고, 미리 추정한 5.8%와 비슷합니다. 늘어난 플립플롭은 대부분 방향값을 보관하는 레지스터입니다. 배치배선 후 200메가헤르츠에서 setup과 hold를 모두 만족했고, hold는 초안과 달리 fast 코너까지 확인했습니다. 배치배선 면적에는 초안 흐름에 없던 배선 후 최적화와 hold·fanout 수정이 포함돼 있습니다.`);
}

// 16 --------------------------------------------------------------- post-sim
{
  const P = POSTSIM;
  const s = content("보완 설계", "15 · Post-sim", "타이밍 체크를 건 post-sim: 두 코너 모두 비트 일치, 위반 0");
  const tiles = [
    [`0% → ${Math.round((100 * P.annotated) / P.checks)}%`, `SDF 타이밍 체크 적용\n초안 0 / ${fmt(P.draftChecks)} → ${fmt(P.annotated)} / ${fmt(P.checks)}`, C.accent3],
    [`${fmt(P.events)} × 2`, "출력 비트 일치 (모델 = 게이트 넷리스트)\nslow MAXIMUM · fast MINIMUM", C.accent2],
    ["0", "타이밍 위반 · X 출력\n(두 코너 모두)", C.text1],
  ];
  tiles.forEach(([v, l, col], i) => {
    const x = 0.6 + i * 4.1;
    panel(s, x, 1.8, 3.93, 1.5, C.background2, "postsim-tile");
    s.addText(v, T({ x: x + 0.25, y: 1.9, w: 3.5, h: 0.62, fontSize: 28, bold: true, color: col, valign: "bottom", objectName: nm("postsim-value") }));
    s.addText(l, T({ x: x + 0.25, y: 2.58, w: 3.55, h: 0.65, fontSize: 12, color: C.accent5, objectName: nm("postsim-label") }));
  });
  const col = (x, title, color, items, mark) => {
    s.addText(title, T({ x, y: 3.55, w: 5.9, h: 0.4, fontSize: 16, bold: true, color, objectName: nm("postsim-title") }));
    items.forEach((t, i) => {
      const y = 4.08 + i * 0.5;
      s.addShape(S.ellipse, { x, y: y + 0.06, w: 0.26, h: 0.26, fill: { color }, line: { color, width: 0.5 }, objectName: nm("postsim-dot") });
      s.addText(mark, T({ x, y: y + 0.06, w: 0.26, h: 0.26, fontSize: 10, bold: true, color: C.background1, align: "center", valign: "middle", objectName: nm("postsim-mark") }));
      s.addText(t, T({ x: x + 0.4, y, w: 5.5, h: 0.42, fontSize: 12.5, valign: "middle", objectName: nm("postsim-item") }));
    });
  };
  col(0.6, "초안 post-sim", C.accent1, [
    "입력: 패킷 2개(이벤트 1개) 스모크 테스트",
    `MTM TYPICAL인데 SDF typ 칸이 비어 체크 0 / ${fmt(P.draftChecks)}`,
    "RECREM이 합쳐져 셀 모델과 불일치 215건",
    "hold는 slow 코너만 확인",
  ], "×");
  col(6.83, "최종 post-sim (대회 서버 Xcelium)", C.accent3, [
    `공식 롤 12프레임, 이벤트 ${fmt(P.events)}개, 10% 메모리 정지`,
    `slow는 MAXIMUM, fast는 MINIMUM: 경로 지연 ${fmt(P.paths)}개 100% 적용`,
    "RECOVERY·REMOVAL 분리, hold 최적화는 fast 코너",
    "입출력 시점은 SDC와 같게(에지 후 0.5 ns, 다음 에지 0.5 ns 전)",
  ], "✓");
  s.addText(`미적용 ${P.removal}개는 리셋 해제 hold 체크: 셀 모델은 $hold(CK, RN), SDF는 REMOVAL로 적어 짝이 맞지 않아 모델 기본값으로 검사. setuphold·recovery·width ${fmt(P.annotated)}개는 모두 적용 · SDF: write_sdf -recrem split, min = fast_view, max = slow_view · Xcelium +neg_tchk`, T({ x: 0.6, y: 6.2, w: 12.13, h: 0.55, fontSize: 11, color: C.accent5, objectName: "postsim-note" }));
  s.addNotes(`post-sim도 다시 했습니다. 초안의 post-sim은 SDF를 TYPICAL로 읽었는데 typ 값이 비어 있어서 타이밍 체크가 하나도 적용되지 않았습니다. 최종 흐름은 slow 코너를 MAXIMUM, fast 코너를 MINIMUM으로 읽고, 공식 롤 녹화 12프레임, 이벤트 98만 개를 메모리 정지와 함께 넣었습니다. 두 코너 모두 출력이 모델과 비트 단위로 일치했고, 타이밍 위반과 X는 없었습니다. 타이밍 체크는 89%에 SDF 값이 들어갔고, 나머지는 셀 모델과 SDF의 표기가 달라 모델 기본값으로 검사한 리셋 해제 체크입니다.`);
}

// 17 --------------------------------------------------------------- pros / cons
{
  const s = content("정리", "16 · 장단점과 고려 사항", "장점, 한계, 그리고 시스템에서 정할 것");
  const cols = [
    ["장점", C.accent3, [
      "방향값 교체가 프레임 경계에서 결정적 — 호스트 타이밍과 무관",
      "누락·지연·데이터 끊김을 카운터로 관측",
      "1 event/cycle, 무손실 backpressure",
      "3곱셈 구조로 곱셈기 25% 절감",
    ]],
    ["한계", C.accent1, [
      "2D 회전 + 이동 모델: 넓은 화각의 큰 yaw·pitch에는 원근 오차",
      "방향값은 칩 밖(IMU·추정기)에서 공급해야 함",
      "디코더 직렬화로 처리율은 이벤트 비율에 의존(약 150 MEv/s)",
      `셀 면적 ${SYNTH_GROWTH}(합성), 새 프레임은 매퍼가 빌 때까지 최대 3 cycle 대기`,
    ]],
    ["고려 사항", C.accent4, [
      "버스트: 가장 바쁜 프레임이 주기의 71% → 입력 버퍼 크기 결정",
      "같은 주소에 여러 이벤트: 누적·포화 정책은 SRAM 쪽",
      "방향 공급 지연이 프레임 주기를 넘으면 지체(스트레스 결과)",
      "태그 8 bit: ±127프레임 범위",
    ]],
  ];
  cols.forEach(([h, color, items], i) => {
    const x = 0.6 + i * 4.1;
    panel(s, x, 1.8, 3.93, 3.75, C.background2, "pros-col");
    s.addShape(S.ellipse, { x: x + 0.3, y: 2.05, w: 0.26, h: 0.26, fill: { color }, line: { color, width: 0.5 }, objectName: nm("pros-dot") });
    s.addText(h, T({ x: x + 0.7, y: 1.95, w: 3.0, h: 0.45, fontSize: 18, bold: true, valign: "middle", objectName: nm("pros-title") }));
    s.addText(bullets(items, { space: 10 }), T({ x: x + 0.3, y: 2.6, w: 3.4, h: 2.85, fontSize: 13.5, objectName: nm("pros-items") }));
  });
  panel(s, 0.6, 5.8, 12.13, 0.95, C.text2, "insight-panel");
  s.addText([
    { text: "핵심 판단  ", options: { bold: true, color: C.background1 } },
    { text: "정확도는 계산보다 적용 시점이 좌우한다 — 계수 양자화·반올림 오차 약 0.5 px, 한 프레임 어긋남 최대 5 px", options: { color: C.accent6 } },
  ], T({ x: 0.85, y: 5.88, w: 11.7, h: 0.8, fontSize: 14, valign: "middle", objectName: "insight-text" }));
  s.addNotes("장단점을 정리합니다. 장점은 방향값 교체가 호스트 타이밍과 무관하게 결정적이고, 누락과 지연, 데이터 끊김까지 관측된다는 점입니다. 한계는 2D 모델이라 넓은 화각의 큰 좌우 회전에는 원근 오차가 생기고, 방향값은 칩 밖에서 공급해야 한다는 점입니다. 시스템 차원에서는 버스트를 흡수할 입력 버퍼 크기, 같은 주소에 여러 이벤트가 쓰일 때의 누적 정책, 방향 공급 지연을 함께 정해야 합니다.");
}

// 18 --------------------------------------------------------------- closing
{
  const s = addSlide("CLOSING_DARK", "정리");
  motif(s, true);
  s.addText("17 · 정리", { placeholder: "kicker" });
  s.addText("정리와 다음 단계", { placeholder: "title" });
  const big = [
    ["3 / 3", "공식 녹화 world map", C.background1],
    ["2.5억", "이벤트 RTL = 모델 (비트 일치)", C.background1],
    ["150 MEv/s", "디코더 포함 처리율 (평균 대비 2.8×)", C.background1],
    ["200 MHz", "배치배선 · post-sim 위반 0 (slow·fast)", C.background1],
  ];
  big.forEach(([v, l, col], i) => {
    const x = 0.6 + i * 3.08;
    s.addText(v, T({ x, y: 1.9, w: 2.95, h: 0.9, fontSize: 38, bold: true, color: col, valign: "bottom", objectName: nm("close-value") }));
    s.addText(l, T({ x, y: 2.85, w: 2.95, h: 0.6, fontSize: 13, color: C.accent6, objectName: nm("close-label") }));
  });
  s.addText("다음 단계", T({ x: 0.6, y: 3.9, w: 6.0, h: 0.45, fontSize: 18, bold: true, color: C.background1, objectName: "next-title" }));
  const next = [
    ["전력", "post-sim 활동률(VCD)로 전력 재계산 (현재는 vectorless)"],
    ["방향 공급 사양", "IMU·추정기와 프레임 태그 프로토콜, 지연 한도 정의"],
    ["확장", "넓은 화각 yaw용 호모그래피, 입력 버스트 FIFO"],
  ];
  next.forEach(([h, d], i) => {
    const y = 4.5 + i * 0.72;
    s.addShape(S.ellipse, { x: 0.6, y: y + 0.1, w: 0.2, h: 0.2, fill: { color: i === 0 ? C.accent1 : C.accent2 }, line: { color: i === 0 ? C.accent1 : C.accent2, width: 0.5 }, objectName: nm("next-dot") });
    s.addText([{ text: h + "  ", options: { bold: true, color: C.background1 } }, { text: d, options: { color: C.accent6 } }], T({ x: 1.0, y, w: 11.7, h: 0.42, fontSize: 15, valign: "middle", objectName: nm("next-item") }));
  });
  s.addNotes("정리하겠습니다. 공식 녹화 세 개 모두에서 world map을 만들었고, 2억 5천만 이벤트 전체가 모델과 비트 단위로 일치했습니다. 처리율은 평균 입력보다 2.8배 빠르고, 방향값이 바뀌는 순간은 하드웨어가 보장합니다. 최종 설계는 대회 서버에서 200메가헤르츠 배치배선과 타이밍 체크를 건 post-sim을 통과했습니다. 다음은 실제 활동률로 전력을 다시 계산하고 방향 공급 사양을 정하는 것입니다. 감사합니다.");
}

// ------------------------------------------------------------------ write
(async () => {
  await pres.writeFile({ fileName: OUT });
  if (APPLY_THEME) {
    const { applyTheme } = require(APPLY_THEME);
    await applyTheme(OUT, THEME);
  }
  // East Asian theme fonts: pptxgenjs leaves them empty; set them so Hangul uses Malgun Gothic.
  const JSZip = require(require.resolve("jszip", { paths: [require.resolve("pptxgenjs")] }));
  const zip = await JSZip.loadAsync(fs.readFileSync(OUT));
  const themePath = Object.keys(zip.files).find((f) => /^ppt\/theme\/theme\d+\.xml$/.test(f));
  let xml = await zip.file(themePath).async("string");
  xml = xml.replace(/<a:ea typeface="[^"]*"\/>/g, `<a:ea typeface="${THEME.bodyFontFace}"/>`);
  zip.file(themePath, xml);
  fs.writeFileSync(OUT, await zip.generateAsync({ type: "nodebuffer", compression: "DEFLATE" }));
  console.log("wrote", OUT);
})();
