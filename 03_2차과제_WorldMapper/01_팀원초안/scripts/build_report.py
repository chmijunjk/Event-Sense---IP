#!/usr/bin/env python3
"""Build the final Korean detailed design report as a verified PDF."""

from __future__ import annotations

import gzip
from pathlib import Path

from reportlab.graphics.charts.barcharts import VerticalBarChart
from reportlab.graphics.shapes import Drawing, Rect, String
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate,
    Flowable,
    Frame,
    Image,
    KeepTogether,
    PageBreak,
    PageTemplate,
    Paragraph,
    Preformatted,
    Spacer,
    Table,
    TableStyle,
)


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output" / "pdf" / "NEXUS_2차_상세설계보고서.pdf"
NAVY = colors.HexColor("#07111F")
INK = colors.HexColor("#172436")
MUTED = colors.HexColor("#607086")
TEAL = colors.HexColor("#00A878")
CYAN = colors.HexColor("#008FC7")
MAGENTA = colors.HexColor("#CF3D83")
LIGHT = colors.HexColor("#EEF3F7")
LINE = colors.HexColor("#C7D2DE")


pdfmetrics.registerFont(TTFont("Malgun", "C:/Windows/Fonts/malgun.ttf"))
pdfmetrics.registerFont(TTFont("Malgun-Bold", "C:/Windows/Fonts/malgunbd.ttf"))
pdfmetrics.registerFontFamily("Malgun", normal="Malgun", bold="Malgun-Bold")


class ArchitectureDiagram(Flowable):
    def __init__(self, width=170 * mm, height=58 * mm):
        super().__init__()
        self.width = width
        self.height = height

    def draw(self):
        c = self.canv
        c.saveState()
        boxes = [
            (0, "DELTA\npacket"),
            (37 * mm, "packet\ndecoder"),
            (78 * mm, "3-mul\nmapper"),
            (119 * mm, "bounds +\naddress"),
        ]
        for x, label in boxes:
            c.setFillColor(LIGHT)
            c.setStrokeColor(CYAN)
            c.setLineWidth(1.2)
            c.roundRect(x, 16 * mm, 31 * mm, 27 * mm, 3 * mm, fill=1, stroke=1)
            c.setFillColor(INK)
            c.setFont("Malgun-Bold", 9)
            lines = label.split("\n")
            for idx, line in enumerate(lines):
                c.drawCentredString(x + 15.5 * mm, 32 * mm - idx * 5 * mm, line)
            if x < 119 * mm:
                c.setStrokeColor(TEAL)
                c.setLineWidth(2)
                c.line(x + 31 * mm, 29.5 * mm, x + 36 * mm, 29.5 * mm)
                c.line(x + 34 * mm, 31 * mm, x + 36 * mm, 29.5 * mm)
                c.line(x + 34 * mm, 28 * mm, x + 36 * mm, 29.5 * mm)
        c.setFillColor(NAVY)
        c.roundRect(153 * mm, 8 * mm, 17 * mm, 43 * mm, 2 * mm, fill=1, stroke=0)
        c.setFillColor(colors.white)
        c.setFont("Malgun-Bold", 8)
        for idx, line in enumerate(["4096", "x", "2048", "SRAM"]):
            c.drawCentredString(161.5 * mm, 39 * mm - idx * 6 * mm, line)
        c.setStrokeColor(TEAL)
        c.setLineWidth(2)
        c.line(150 * mm, 29.5 * mm, 153 * mm, 29.5 * mm)
        c.setFillColor(MUTED)
        c.setFont("Malgun", 7.5)
        c.drawString(37 * mm, 7 * mm, "valid/ready backpressure")
        c.drawString(78 * mm, 7 * mm, "Q1.14, 4-cycle pipeline")
        c.restoreState()


class RotationDiagram(Flowable):
    def __init__(self, width=170 * mm, height=74 * mm):
        super().__init__()
        self.width = width
        self.height = height

    def draw(self):
        c = self.canv
        c.saveState()
        c.setStrokeColor(LINE)
        c.setFillColor(colors.HexColor("#F8FAFC"))
        c.roundRect(0, 0, self.width, self.height, 4 * mm, fill=1, stroke=1)
        c.setFillColor(INK)
        c.setFont("Malgun-Bold", 11)
        c.drawString(8 * mm, 61 * mm, "4개 곱셈식")
        c.drawString(94 * mm, 61 * mm, "3개 곱셈식")
        c.setFont("Courier", 9)
        left = ["x' = c*u - s*v", "y' = s*u + c*v", "", "multiplier = 4"]
        right = ["p = c*(u+v)", "q = (s-c)*u", "r = (s+c)*v", "x'=p-r, y'=p+q"]
        for idx, line in enumerate(left):
            c.drawString(10 * mm, 49 * mm - idx * 9 * mm, line)
        for idx, line in enumerate(right):
            c.drawString(96 * mm, 49 * mm - idx * 9 * mm, line)
        c.setStrokeColor(TEAL)
        c.setLineWidth(2.5)
        c.line(82 * mm, 15 * mm, 89 * mm, 15 * mm)
        c.line(87 * mm, 17 * mm, 89 * mm, 15 * mm)
        c.line(87 * mm, 13 * mm, 89 * mm, 15 * mm)
        c.setFillColor(TEAL)
        c.setFont("Malgun-Bold", 9)
        c.drawCentredString(85.5 * mm, 21 * mm, "25% 감소")
        c.restoreState()


def paragraph_style(name, **kwargs):
    base = dict(
        fontName="Malgun",
        fontSize=9.3,
        leading=15,
        textColor=INK,
        wordWrap="CJK",
        spaceAfter=5,
    )
    base.update(kwargs)
    return ParagraphStyle(name, **base)


styles = getSampleStyleSheet()
P = paragraph_style("Body")
SMALL = paragraph_style("Small", fontSize=8, leading=12, textColor=MUTED)
H1 = paragraph_style("H1", fontName="Malgun-Bold", fontSize=22, leading=28, textColor=NAVY, spaceBefore=3, spaceAfter=13)
H2 = paragraph_style("H2", fontName="Malgun-Bold", fontSize=14, leading=20, textColor=CYAN, spaceBefore=8, spaceAfter=7)
CALLOUT = paragraph_style("Callout", fontName="Malgun-Bold", fontSize=11, leading=17, textColor=colors.white, alignment=TA_CENTER)
CODE = ParagraphStyle("Code", fontName="Courier", fontSize=7.8, leading=11, textColor=INK, backColor=LIGHT, borderColor=LINE, borderWidth=0.5, borderPadding=8, spaceAfter=7)


def tbl(data, widths, header=True, font_size=8.2):
    table = Table(data, colWidths=widths, repeatRows=1 if header else 0, hAlign="LEFT")
    commands = [
        ("FONTNAME", (0, 0), (-1, -1), "Malgun"),
        ("FONTSIZE", (0, 0), (-1, -1), font_size),
        ("LEADING", (0, 0), (-1, -1), font_size + 4),
        ("TEXTCOLOR", (0, 0), (-1, -1), INK),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("GRID", (0, 0), (-1, -1), 0.45, LINE),
        ("LEFTPADDING", (0, 0), (-1, -1), 6),
        ("RIGHTPADDING", (0, 0), (-1, -1), 6),
        ("TOPPADDING", (0, 0), (-1, -1), 5),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
        ("ROWBACKGROUNDS", (0, 1 if header else 0), (-1, -1), [colors.white, colors.HexColor("#F6F8FA")]),
    ]
    if header:
        commands += [
            ("BACKGROUND", (0, 0), (-1, 0), NAVY),
            ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
            ("FONTNAME", (0, 0), (-1, 0), "Malgun-Bold"),
        ]
    table.setStyle(TableStyle(commands))
    return table


def metric_strip(items):
    data = [[Paragraph(f"<b>{value}</b><br/><font size='7' color='#607086'>{label}</font>", paragraph_style(f"m{idx}", alignment=TA_CENTER, fontSize=13, leading=15)) for idx, (value, label) in enumerate(items)]]
    table = Table(data, colWidths=[170 * mm / len(items)] * len(items), rowHeights=[24 * mm])
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), colors.HexColor("#EDF7F4")),
        ("BOX", (0, 0), (-1, -1), 0.6, colors.HexColor("#A7DCCB")),
        ("INNERGRID", (0, 0), (-1, -1), 0.6, colors.HexColor("#A7DCCB")),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
    ]))
    return table


def power_chart():
    drawing = Drawing(470, 210)
    chart = VerticalBarChart()
    chart.x = 45
    chart.y = 35
    chart.height = 145
    chart.width = 370
    chart.data = [[0.7893, 0.8705]]
    chart.categoryAxis.categoryNames = ["Genus", "Innovus"]
    chart.valueAxis.valueMin = 0
    chart.valueAxis.valueMax = 1.0
    chart.valueAxis.valueStep = 0.2
    chart.valueAxis.labelTextFormat = "%0.1f"
    chart.bars[0].fillColor = TEAL
    chart.bars[0].strokeColor = TEAL
    drawing.add(chart)
    drawing.add(String(150, 190, "Power estimate at 200 MHz (mW)", fontName="Malgun-Bold", fontSize=11, fillColor=INK))
    drawing.add(String(115, 12, "vectorless", fontName="Malgun", fontSize=8, fillColor=MUTED))
    drawing.add(String(302, 12, "post-route RC", fontName="Malgun", fontSize=8, fillColor=MUTED))
    return drawing


def page(canvas, doc):
    canvas.saveState()
    if doc.page == 1:
        canvas.setFillColor(NAVY)
        canvas.rect(0, 0, A4[0], A4[1], fill=1, stroke=0)
        canvas.setStrokeColor(TEAL)
        canvas.setLineWidth(8)
        canvas.line(22 * mm, 250 * mm, 22 * mm, 55 * mm)
        canvas.setFillColor(colors.white)
        canvas.setFont("Malgun-Bold", 26)
        canvas.drawString(36 * mm, 224 * mm, "DELTA AER World Mapper")
        canvas.setFont("Malgun-Bold", 18)
        canvas.drawString(36 * mm, 210 * mm, "2차 최종 설계 결과")
        canvas.setFillColor(colors.HexColor("#A9B8C9"))
        canvas.setFont("Malgun", 11)
        canvas.drawString(36 * mm, 195 * mm, "960 x 720 pixel coordinate to 4096 x 2048 world memory")
        canvas.setFillColor(TEAL)
        canvas.setFont("Malgun-Bold", 12)
        canvas.drawString(36 * mm, 74 * mm, "NEXUS")
        canvas.setFillColor(colors.white)
        canvas.setFont("Malgun", 10)
        canvas.drawString(36 * mm, 64 * mm, "AI 반도체 회로 설계 경진대회")
        canvas.drawString(36 * mm, 56 * mm, "Digital 2차 과제 | 2026-09-30 기준")
    else:
        canvas.setStrokeColor(colors.HexColor("#D8E0E8"))
        canvas.line(20 * mm, 282 * mm, 190 * mm, 282 * mm)
        canvas.setFillColor(MUTED)
        canvas.setFont("Malgun", 7.5)
        canvas.drawString(20 * mm, 286 * mm, "NEXUS 2차 과제 | DELTA AER World Mapper")
        canvas.drawRightString(190 * mm, 12 * mm, str(doc.page - 1))
    canvas.restoreState()


def add_section(story, title):
    story += [Paragraph(title, H1)]


def build_story():
    story = [Spacer(1, 240 * mm), PageBreak()]

    add_section(story, "1. 설계 요약")
    story += [
        Paragraph("고정된 위치의 960 x 720 DELTA DVS가 방향을 바꿀 때 발생하는 이벤트를 4096 x 2048 world memory 주소로 변환하는 디지털 코어를 RTL부터 GDS까지 구현했다.", P),
        Spacer(1, 4 * mm),
        metric_strip([("200 MHz", "post-route 통과"), ("0.8705 mW", "post-route 전력"), ("9,968.958 um2", "post-route 셀 면적"), ("0 / 0", "DRC / 연결성")]),
        Spacer(1, 7 * mm),
        Paragraph("핵심 판단", H2),
        Paragraph("공식 데이터의 최대 평균 이벤트율 약 55.4 MEvents/s에 대해 200 MEvents/s 처리 구조를 확보했다. 3-multiplier 회전식, valid/ready backpressure, 범위 밖 좌표 drop을 포함하며, 공식 trace 3,321개 이벤트를 golden model과 exact compare했다.", P),
        Paragraph("제출 범위", H2),
        tbl([
            ["요구 항목", "증빙"],
            ["회로도", "구조도, 3-multiplier datapath, RTL hierarchy"],
            ["Layout", "GDS, DEF, 배치배선 시각화"],
            ["Po-Sim", "post-route netlist + SDF, Xcelium PASS"],
            ["기능 점검", "directed test + official DELTA trace exact match"],
            ["면적·전력", "Genus와 Innovus report"],
        ], [38 * mm, 132 * mm]),
        PageBreak(),
    ]

    add_section(story, "2. 과제 정의와 설계 경계")
    story += [
        Paragraph("오리엔테이션의 Digital 2차 과제는 n x m 시각 신경의 출력을 더 큰 N x M world memory에 매핑하고, 센서 위치는 고정한 채 방향 변화만 반영하는 회로를 요구한다.", P),
        tbl([
            ["항목", "설정", "근거"],
            ["n x m", "960 x 720", "공식 DELTA DVS 데이터"],
            ["N x M", "4096 x 2048", "23-bit power-of-two address"],
            ["크기 비율", "약 12.1배", "8,388,608 / 691,200 pixels"],
            ["센서 위치", "고정", "world 중심 레지스터"],
            ["센서 방향", "가변", "Q1.14 sine/cosine"],
        ], [35 * mm, 48 * mm, 87 * mm]),
        Paragraph("PPA 경계", H2),
        Paragraph("외부 world SRAM의 bit-cell 면적과 전력은 코어 PPA에서 제외했다. 제공된 PDK에 SRAM macro가 없으므로 표준셀 플립플롭으로 8.39 Mbit를 구현하면 좌표 변환 로직의 PPA를 왜곡한다. 본 코어는 23-bit address, polarity, frame, valid/ready write request까지 제공한다.", P),
        Paragraph("검증 기준", H2),
        Paragraph("slow corner 0.9 V, 125 C, 5.0 ns clock, post-route QRC extraction과 OCV 분석을 기준으로 한다. 전력은 실제 SAIF가 아닌 vectorless estimate이므로 절대 실측값이 아니다.", P),
        PageBreak(),
    ]

    add_section(story, "3. 공식 DELTA 데이터")
    story += [
        Image(str(ROOT / "assets" / "dataset_comparison.png"), width=170 * mm, height=78 * mm),
        Spacer(1, 4 * mm),
        tbl([
            ["파일", "frame-end", "event", "시간", "평균률"],
            ["09-15 14:27:41", "2,061", "86,778,745", "1.59 s", "54.6 M/s"],
            ["09-22 16:42:32", "2,062", "75,340,609", "1.59 s", "47.4 M/s"],
            ["09-22 16:42:44", "2,053", "88,075,183", "1.59 s", "55.4 M/s"],
        ], [44 * mm, 25 * mm, 36 * mm, 25 * mm, 30 * mm]),
        Paragraph("첫 파일은 수평 방향 변화가 두드러지고, 두 번째와 세 번째 파일은 동일한 실내 장면에서 회전 방향이 다르다. 회로 검증에는 첫 파일의 첫 COLUMN 이후 4,096 packet word를 사용했다.", P),
        PageBreak(),
    ]

    add_section(story, "4. 회로 구조")
    story += [
        ArchitectureDiagram(),
        Paragraph("DELTA packet decoder", H2),
        Paragraph("COLUMN 패킷에서 column, frame, mirror 문맥을 보존한다. SGROUP의 OFF/ON mask와 MGROUP의 두 row-group mask를 priority encoder로 직렬화한다. 마스크가 남아 있는 동안 pkt_ready를 낮춰 데이터 손실을 방지한다.", P),
        Paragraph("좌표 변환기", H2),
        Paragraph("센서 중심을 원점으로 옮긴 뒤 3-multiplier 회전식을 적용한다. 4-stage global-stall pipeline은 출력 backpressure 중 주소와 부가정보를 유지한다.", P),
        Paragraph("메모리 주소 생성기", H2),
        Paragraph("world 범위를 검사하고 유효 좌표만 `{world_y, world_x}` 23-bit 주소로 출력한다. 범위 밖 이벤트는 drop counter에 기록한다.", P),
        PageBreak(),
    ]

    add_section(story, "5. DELTA 패킷 디코딩")
    story += [
        tbl([
            ["형식", "주요 필드", "동작"],
            ["COLUMN", "type[31:26]=1, mirror, frame, column", "열 문맥 갱신"],
            ["SGROUP", "offset=0, group, OFF mask, ON mask", "최대 16 event 직렬화"],
            ["MGROUP", "offset>0, group1/2 mask, polarity", "mirror에 따라 group2 주소 계산"],
            ["TIMESTAMP", "type=2", "metadata consume"],
            ["FRAME END", "type=3", "metadata consume"],
        ], [31 * mm, 75 * mm, 64 * mm]),
        Paragraph("직렬화 순서", H2),
        Preformatted("SGROUP: OFF mask[7:0] -> ON mask[7:0]\nMGROUP: group1 mask[7:0] -> group2 mask[15:8]\nEach mask: lowest active bit first", CODE),
        Paragraph("패킷 카운터, 복원 이벤트 카운터, 형식 오류 카운터를 제공해 기능 점검과 실시간 상태 확인에 활용한다.", P),
        PageBreak(),
    ]

    add_section(story, "6. 3-Multiplier 좌표 변환")
    story += [
        RotationDiagram(),
        Paragraph("좌표식", H2),
        Preformatted("u = x - 480,  v = y - 360\nX = X0 + round(c*u - s*v)\nY = Y0 + round(s*u + c*v)\naddr = Y * 4096 + X", CODE),
        Paragraph("c와 s는 signed Q1.14이며 1.0은 16384다. 3개의 multiplier와 add/subtract를 4-cycle pipeline으로 분리했다. 출력이 막히면 전체 pipeline을 정지해 valid 데이터의 안정성을 보장한다.", P),
        PageBreak(),
    ]

    add_section(story, "7. RTL 기능 검증")
    story += [
        tbl([
            ["시험", "입력", "예상", "결과"],
            ["0도 중심", "(480,360)", "(2048,1024)", "PASS"],
            ["0도 변위", "(490,360)", "(2058,1024)", "PASS"],
            ["90도 회전", "(490,360)", "(2048,1034)", "PASS"],
            ["backpressure", "mem_ready=0", "주소 안정", "PASS"],
            ["범위 밖", "world center=0", "drop=1", "PASS"],
        ], [36 * mm, 44 * mm, 55 * mm, 25 * mm]),
        Spacer(1, 8 * mm),
        Preformatted("WORLD_MAPPER_TEST_PASS packets=8 decoded=4 mapped=3 dropped=1", CODE),
        Paragraph("검증은 Cadence Xcelium 23.09에서 수행했다. 테스트벤치는 출력 handshake마다 x, y, polarity, frame, linear address를 scoreboard와 비교한다.", P),
        PageBreak(),
    ]

    add_section(story, "8. 공식 데이터 기능 검증")
    story += [
        Image(str(ROOT / "assets" / "dataset_0915_montage.png"), width=170 * mm, height=92 * mm),
        Spacer(1, 4 * mm),
        metric_strip([("4,096", "packet words"), ("3,321", "decoded events"), ("0", "format errors"), ("100%", "exact match")]),
        Spacer(1, 6 * mm),
        Preformatted("WORLD_MAPPER_REAL_DATA_PASS packets=4096 events=3321 errors=0", CODE),
        Paragraph("Python golden model과 RTL이 `{frame, polarity, world_y, world_x}` 32-bit 비교에서 모두 일치했다. memory output에는 주기적인 backpressure를 넣어 stall 복구도 동시에 검증했다.", P),
        PageBreak(),
    ]

    add_section(story, "9. 합성 결과")
    story += [
        tbl([
            ["항목", "결과", "조건"],
            ["cell count", "3,770", "scan flop 제외"],
            ["sequential", "513", "DFF"],
            ["combinational", "3,257", "logic + arithmetic"],
            ["cell area", "9,716.220 um2", "timing library area"],
            ["setup WNS", "+0.408 ns", "5.0 ns clock"],
            ["TNS", "0.000 ns", "violating path 0"],
            ["vectorless power", "0.7893 mW", "200 MHz"],
        ], [48 * mm, 48 * mm, 74 * mm]),
        Paragraph("Cadence Genus 23.14와 gpdk045 slow_vdd1v0 library를 사용했다. 자동 scan flop 선택을 금지해 물리설계에서 불완전 scan chain을 추론하지 않도록 했다.", P),
        PageBreak(),
    ]

    add_section(story, "10. 배치배선과 Layout")
    story += [
        Image(str(ROOT / "assets" / "layout_def.png"), width=156 * mm, height=121.3 * mm, hAlign="CENTER"),
        Spacer(1, 4 * mm),
        metric_strip([("3,793", "instances"), ("63.583%", "density"), ("0", "DRC"), ("0", "connectivity")]),
        Spacer(1, 5 * mm),
        Paragraph("Metal5/Metal6 core ring, Metal1 standard-cell power rail 연결, clock tree, timing-driven detailed route를 수행했다. 최종 GDS와 DEF를 제출 증빙으로 보존했다.", P),
        PageBreak(),
    ]

    add_section(story, "11. Post-Route Timing")
    story += [
        tbl([
            ["모드", "WNS", "TNS", "위반 경로", "전체 경로"],
            ["setup", "+0.056 ns", "0.000 ns", "0", "730"],
            ["hold", "+0.302 ns", "0.000 ns", "0", "730"],
        ], [38 * mm, 31 * mm, 31 * mm, 32 * mm, 32 * mm]),
        Spacer(1, 9 * mm),
        metric_strip([("5.0 ns", "clock period"), ("200 MHz", "검증 주파수"), ("QRC", "post-route RC"), ("OCV", "CPPR both")]),
        Spacer(1, 8 * mm),
        Paragraph("setup slack이 56 ps로 작으므로 200 MHz만 보증한다. 200 MHz보다 높은 주파수는 추가 물리 최적화와 corner sweep 없이 보고하지 않는다.", P),
        Paragraph("DRC와 연결성", H2),
        Preformatted("No DRC violations were found\nFound no problems or warnings", CODE),
        PageBreak(),
    ]

    add_section(story, "12. 전력과 면적")
    story += [
        power_chart(),
        tbl([
            ["항목", "Genus", "Innovus", "변화"],
            ["cell area", "9,716.220 um2", "9,968.958 um2", "+2.60%"],
            ["total power", "0.7893 mW", "0.8705 mW", "+10.3%"],
            ["internal", "0.5855 mW", "0.5622 mW", "-"],
            ["switching", "0.2036 mW", "0.3081 mW", "-"],
            ["leakage", "0.000207 mW", "0.000221 mW", "-"],
        ], [43 * mm, 40 * mm, 44 * mm, 33 * mm]),
        Paragraph("배선 부하와 clock tree 때문에 면적과 전력이 증가했다. 전력은 vectorless activity 기반 추정이며 SRAM, pad, package 전력을 포함하지 않는다.", P),
        PageBreak(),
    ]

    add_section(story, "13. Post-Layout Simulation")
    story += [
        Paragraph("Innovus post-route netlist와 SDF, slow cell model을 Xcelium에 적용했다. 센서 중심 (480,360), frame 12, ON event의 기대 world 좌표는 (2048,1024)다.", P),
        Preformatted("SDF scope : tb_dvs_world_mapper_postsim.dut\nclock     : 5.0 ns\nexpected  : addr = {1024, 2048} = 4,196,352\n\nWORLD_MAPPER_POSTSIM_PASS addr=4196352\nWORLD_MAPPER_POSTSIM_RUN_PASS", CODE),
        Paragraph("gate-level timing check가 활성화된 상태에서 중심 이벤트 주소, polarity, frame을 확인했다.", P),
        Spacer(1, 10 * mm),
        metric_strip([("Netlist", "post-route"), ("SDF", "annotated"), ("Cell model", "slow 0.9 V"), ("Result", "PASS")]),
        PageBreak(),
    ]

    add_section(story, "14. 설계 한계와 확장")
    story += [
        tbl([
            ["현재 범위", "영향", "확장 방향"],
            ["2D rigid rotation", "큰 yaw와 lens distortion 미포함", "programmable affine / homography"],
            ["설정값 안정 조건", "이벤트 중간 계수 변경 가능", "frame-boundary atomic commit"],
            ["외부 SRAM", "동일 주소 충돌 정책 외부화", "accumulator와 saturation"],
            ["vectorless power", "실데이터 activity 미반영", "VCD/SAIF 기반 power"],
            ["단일 코어", "burst peak 처리 여유 제한", "dual mapper 또는 event FIFO"],
        ], [36 * mm, 68 * mm, 66 * mm]),
        Paragraph("현재 결과는 과제의 방향 변경과 pixel-to-world mapping을 충족하는 최소 완결 코어다. 카메라 광학 모델과 world-memory update policy는 상위 시스템 요구에 맞춰 확장한다.", P),
        PageBreak(),
    ]

    add_section(story, "15. 재현과 제출 파일")
    story += [
        Preformatted("source ~/control_digi.cshrc\ncsh scripts/run_rtl_xrun.csh\ncsh scripts/run_real_xrun.csh\ncsh scripts/run_genus.csh\ncsh scripts/run_innovus.csh\ncsh scripts/run_postsim.csh", CODE),
        tbl([
            ["분류", "파일"],
            ["RTL", "delta_packet_decoder.sv, world_coord_mapper_3mul.sv, dvs_world_mapper_top.sv"],
            ["합성", "mapped.v, mapped.sdc, area/timing/power report"],
            ["물리", "postroute.v, SDF, SPEF, DEF, GDS"],
            ["검증", "directed/real/postsim testbench와 log"],
            ["문서", "상세보고서 PDF, 발표자료 PPTX, 10분 발표대본"],
        ], [34 * mm, 136 * mm]),
        Paragraph("원본 PDK와 대용량 DVS archive는 제출 압축에 포함하지 않는다. 재현용 4,096 packet vector와 golden output은 포함한다.", P),
        Paragraph("출처", H2),
        Paragraph("2026년 반도체설계경진대회 오리엔테이션, NRV DELTA SDK 및 주최측 배포 DELTA 데이터, Cadence Xcelium/Genus/Innovus 실행 결과.", SMALL),
    ]
    return story


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    doc = BaseDocTemplate(
        str(OUT),
        pagesize=A4,
        leftMargin=20 * mm,
        rightMargin=20 * mm,
        topMargin=19 * mm,
        bottomMargin=18 * mm,
        title="NEXUS 2차 DELTA AER World Mapper 상세설계보고서",
        author="NEXUS",
    )
    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="normal")
    doc.addPageTemplates([PageTemplate(id="main", frames=frame, onPage=page)])
    doc.build(build_story())
    print(f"REPORT_BUILD_PASS {OUT}")


if __name__ == "__main__":
    main()
