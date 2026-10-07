"""Generate final AER report figures with Pillow (no external plotting runtime).

Chart contracts
---------------
1. fairness_service.png: directed V0 starvation versus V1 round-robin service.
2. payload_bits_per_event.png: V2 payload break-even versus same-row burst length.
3. genus_ppa_100mhz.png: common-constraint pre-layout area/vectorless power.
4. architecture_comparison.png: explicit arbitration and protocol comparison boundaries.
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "04_제출본" / "assets"
OUT.mkdir(parents=True, exist_ok=True)

FONT_REG = Path(r"C:\Windows\Fonts\malgun.ttf")
FONT_BOLD = Path(r"C:\Windows\Fonts\malgunbd.ttf")

W, H = 1800, 1080
WHITE = "#FFFFFF"
BLUE = "#2864A5"
GOLD = "#D5A021"
ORANGE = "#E86A33"
OLIVE = "#708B35"
PINK = "#B85C8E"
NAVY = "#16324F"
LIGHT = "#EAF0F6"
GRID = "#D7DEE8"
MUTED = "#5B6777"
TEXT = "#203040"


def font(size, bold=False):
    path = FONT_BOLD if bold and FONT_BOLD.exists() else FONT_REG
    return ImageFont.truetype(str(path), size)


F_TITLE = font(48, True)
F_SUB = font(27)
F_AXIS = font(28)
F_TICK = font(25)
F_LABEL = font(27, True)
F_SMALL = font(22)


def centered(draw, xy, text, fnt, fill=TEXT, anchor="mm"):
    draw.text(xy, text, font=fnt, fill=fill, anchor=anchor, align="center")


def title(draw, main, sub):
    centered(draw, (W // 2, 72), main, F_TITLE, NAVY)
    centered(draw, (W // 2, 128), sub, F_SUB, MUTED)


def save(img, name):
    img.save(OUT / name, format="PNG", optimize=True, dpi=(220, 220))


def hatch(draw, box, color=NAVY, spacing=24):
    x0, y0, x1, y1 = [int(v) for v in box]
    height = y1 - y0
    for start in range(x0 - height, x1 + spacing, spacing):
        points = []
        for x, y in ((start, y1), (start + height, y0)):
            if x < x0:
                y -= x0 - x
                x = x0
            if x > x1:
                y += x - x1
                x = x1
            y = min(y1, max(y0, y))
            points.append((x, y))
        draw.line(points, fill=color, width=3)


def fairness_figure():
    img = Image.new("RGB", (W, H), WHITE)
    d = ImageDraw.Draw(img)
    title(d, "지속 요청 2개에서 V0 starvation 재현, V1은 균등 서비스",
          "동일 조건: 총 512회 승인, 16×16 request 공간")

    left, top, right, bottom = 180, 210, 1640, 880
    max_y = 570
    for value in range(0, 501, 100):
        y = int(bottom - (value / max_y) * (bottom - top))
        d.line((left, y, right, y), fill=GRID, width=2)
        d.text((left - 24, y), str(value), font=F_TICK, fill=MUTED, anchor="rm")
    d.line((left, top, left, bottom), fill=NAVY, width=4)
    d.line((left, bottom, right, bottom), fill=NAVY, width=4)
    d.text((left, top - 22), "서비스 횟수", font=F_AXIS, fill=TEXT, anchor="lb")

    categories = ["낮은 인덱스\n요청", "높은 인덱스\n요청"]
    fixed = [512, 0]
    rr = [256, 256]
    centers = [610, 1230]
    bar_w = 155
    for i, cx in enumerate(centers):
        for value, offset, color, pattern in (
            (fixed[i], -95, GOLD, "hatch"),
            (rr[i], 95, BLUE, "dot"),
        ):
            x0, x1 = cx + offset - bar_w // 2, cx + offset + bar_w // 2
            y0 = int(bottom - (value / max_y) * (bottom - top))
            d.rectangle((x0, y0, x1, bottom), fill=color, outline=NAVY, width=3)
            if value and pattern == "hatch":
                hatch(d, (x0, y0, x1, bottom))
            if value and pattern == "dot":
                for yy in range(y0 + 18, bottom, 28):
                    for xx in range(x0 + 14, x1, 28):
                        d.ellipse((xx - 3, yy - 3, xx + 3, yy + 3), fill=WHITE)
            centered(d, ((x0 + x1) // 2, max(top + 8, y0 - 26)), str(value), F_LABEL, TEXT)
        centered(d, (cx, bottom + 58), categories[i], F_AXIS, TEXT)

    legend_y = 170
    for x, color, label, pattern in (
        (430, GOLD, "V0 고정 우선순위", "hatch"),
        (1040, BLUE, "V1 라운드로빈", "dot"),
    ):
        d.rectangle((x, legend_y - 25, x + 65, legend_y + 25), fill=color, outline=NAVY, width=2)
        if pattern == "hatch":
            hatch(d, (x, legend_y - 25, x + 65, legend_y + 25), spacing=18)
        else:
            for xx in (x + 18, x + 44):
                d.ellipse((xx - 3, legend_y - 3, xx + 3, legend_y + 3), fill=WHITE)
        d.text((x + 82, legend_y), label, font=F_AXIS, fill=TEXT, anchor="lm")
    d.text((1300, 760), "starvation", font=F_LABEL, fill=ORANGE, anchor="mm")
    d.line((1270, 780, 1135, 865), fill=ORANGE, width=5)
    d.polygon([(1135, 865), (1151, 835), (1165, 858)], fill=ORANGE)
    save(img, "fairness_service.png")


def payload_figure():
    img = Image.new("RGB", (W, H), WHITE)
    d = ImageDraw.Draw(img)
    title(d, "같은 행의 이벤트가 4개 이상 뭉치면 V2 payload가 감소",
          "payload bit/event만 계산: valid/ready, 지연, 처리량, 에너지 제외")
    left, top, right, bottom = 180, 220, 1640, 870
    ks = [1, 2, 3, 4, 8, 16]
    v1 = [8.0] * 6
    v2 = [12.0, 9.0, 8.0, 7.5, 6.75, 6.375]
    ymin, ymax = 5.5, 12.6

    def xp(k):
        return int(left + (k - 1) / 15 * (right - left))

    def yp(v):
        return int(bottom - (v - ymin) / (ymax - ymin) * (bottom - top))

    d.rectangle((xp(4), yp(8), right, bottom), fill="#F1F6E9")
    for val in (6, 7, 8, 9, 10, 11, 12):
        y = yp(val)
        d.line((left, y, right, y), fill=GRID, width=2)
        d.text((left - 24, y), str(val), font=F_TICK, fill=MUTED, anchor="rm")
    d.line((left, top, left, bottom), fill=NAVY, width=4)
    d.line((left, bottom, right, bottom), fill=NAVY, width=4)
    for k in ks:
        x = xp(k)
        d.line((x, bottom, x, bottom + 12), fill=NAVY, width=3)
        d.text((x, bottom + 36), str(k), font=F_TICK, fill=TEXT, anchor="ma")
    centered(d, ((left + right) // 2, 1000), "같은 행에서 묶인 이벤트 수 k", F_AXIS)
    d.text((left, top - 22), "payload bit / event", font=F_AXIS, fill=TEXT, anchor="lb")

    for series, color, marker in ((v1, BLUE, "square"), (v2, ORANGE, "circle")):
        points = [(xp(k), yp(v)) for k, v in zip(ks, series)]
        d.line(points, fill=color, width=8, joint="curve")
        for x, y in points:
            if marker == "square":
                d.rectangle((x - 11, y - 11, x + 11, y + 11), fill=WHITE, outline=color, width=6)
            else:
                d.ellipse((x - 12, y - 12, x + 12, y + 12), fill=WHITE, outline=color, width=6)
    for k, v in zip(ks, v2):
        d.text((xp(k), yp(v) - 27), f"{v:g}", font=F_SMALL, fill=ORANGE, anchor="ms")
    x3 = xp(3)
    d.line((x3, top, x3, bottom), fill=OLIVE, width=4)
    d.text((x3 + 30, top + 52), "k=3 손익분기", font=F_LABEL, fill=OLIVE, anchor="la")
    d.line((x3 + 25, top + 90, x3, yp(8) - 20), fill=OLIVE, width=4)

    for x, color, label, marker in (
        (780, BLUE, "V1-row flat (8-bit 주소)", "square"),
        (1260, ORANGE, "V2 row frame (6-bit word)", "circle"),
    ):
        if marker == "square":
            d.rectangle((x - 12, 175 - 12, x + 12, 175 + 12), fill=WHITE, outline=color, width=5)
        else:
            d.ellipse((x - 12, 175 - 12, x + 12, 175 + 12), fill=WHITE, outline=color, width=5)
        d.text((x + 25, 175), label, font=F_SMALL, fill=TEXT, anchor="lm")
    save(img, "payload_bits_per_event.png")


def ppa_figure():
    img = Image.new("RGB", (W, 1500), WHITE)
    d = ImageDraw.Draw(img)
    centered(d, (W // 2, 72), "동일 45 nm·100 MHz Genus 합성 비교", F_TITLE, NAVY)
    centered(d, (W // 2, 130), "pre-layout cell area / vectorless power (절대 실리콘 보증값 아님)", F_SUB, MUTED)
    labels = ["V0\nfixed", "V1\nflat RR", "V1\nFIFO d4", "V1-row\nF0", "V2\nframe F0"]
    colors = [GOLD, BLUE, PINK, OLIVE, ORANGE]
    data = [
        ("Cell area (library unit)", [1095.084, 2512.674, 2899.476, 1438.794, 1483.938], "{:.1f}"),
        ("Vectorless power (µW)", [7.63186, 31.8016, 44.1370, 19.9171, 20.1652], "{:.1f}"),
    ]
    left, right = 190, 1640
    for panel, (ylabel, values, fmt) in enumerate(data):
        top = 220 + panel * 590
        bottom = top + 430
        maxv = max(values) * 1.22
        for frac in (0, .25, .5, .75, 1.0):
            y = int(bottom - frac * (bottom - top))
            d.line((left, y, right, y), fill=GRID, width=2)
            d.text((left - 24, y), fmt.format(maxv * frac), font=F_TICK, fill=MUTED, anchor="rm")
        d.line((left, top, left, bottom), fill=NAVY, width=4)
        d.line((left, bottom, right, bottom), fill=NAVY, width=4)
        d.text((left, top - 22), ylabel, font=F_AXIS, fill=TEXT, anchor="lb")
        spacing = (right - left) / len(values)
        barw = 165
        for i, (value, color) in enumerate(zip(values, colors)):
            cx = int(left + spacing * (i + .5))
            y0 = int(bottom - value / maxv * (bottom - top))
            d.rectangle((cx - barw // 2, y0, cx + barw // 2, bottom), fill=color, outline=NAVY, width=3)
            d.text((cx, y0 - 20), fmt.format(value), font=F_SMALL, fill=TEXT, anchor="ms")
            if panel == 1:
                centered(d, (cx, bottom + 58), labels[i], F_TICK, TEXT)
    centered(d, (W // 2, 1425),
             "합성 top (V1-row와 V2는 공통 row batcher, FIFO depth 0)", F_AXIS, TEXT)
    save(img, "genus_ppa_100mhz.png")


def rounded_box(d, box, fill, main, sub=None):
    d.rounded_rectangle(box, radius=26, fill=fill, outline=NAVY, width=3)
    x0, y0, x1, y1 = box
    main_color = WHITE if fill in (BLUE, PINK) else NAVY
    sub_color = LIGHT if fill in (BLUE, PINK) else MUTED
    centered(d, ((x0 + x1) // 2, y0 + (y1 - y0) * .43), main, font(28, True), main_color)
    if sub:
        centered(d, ((x0 + x1) // 2, y0 + (y1 - y0) * .72), sub, font(22), sub_color)


def h_arrow(d, x1, y, x2):
    d.line((x1, y, x2 - 20, y), fill=NAVY, width=5)
    d.polygon([(x2, y), (x2 - 26, y - 15), (x2 - 26, y + 15)], fill=NAVY)


def architecture_figure():
    img = Image.new("RGB", (2200, 1300), WHITE)
    d = ImageDraw.Draw(img)
    centered(d, (1100, 80), "비교 경계를 분리한 AER 개선 구조", font(52, True), NAVY)
    centered(d, (1100, 140), "중재 효과와 프로토콜 효과를 같은 숫자로 섞지 않는다", font(29), MUTED)
    rows = [
        (260, "V0", "고정 우선순위", "8-bit flat 주소", GOLD),
        (490, "V1-flat", "라운드로빈 + 선택 FIFO", "8-bit flat 주소", BLUE),
        (720, "V1-row", "행 RR + row snapshot (F0)", "8-bit flat burst", OLIVE),
        (950, "V2", "행 RR + 같은 row snapshot (F0)", "6-bit ROW_HEAD/COL frame", ORANGE),
    ]
    for y, name, middle, output, color in rows:
        d.text((50, y + 63), name, font=font(31, True), fill=NAVY, anchor="lm")
        rounded_box(d, (220, y, 650, y + 126), LIGHT, "256-bit sticky req")
        rounded_box(d, (800, y, 1440, y + 126), color, middle, "중재 / 배치 계층")
        rounded_box(d, (1600, y, 2130, y + 126), LIGHT, output, "valid / ready")
        h_arrow(d, 650, y + 63, 800)
        h_arrow(d, 1440, y + 63, 1600)
    d.rounded_rectangle((740, 225, 1500, 655), radius=30, outline=BLUE, width=6)
    centered(d, (1120, 205), "중재 효과 비교", font(29, True), BLUE)
    d.rounded_rectangle((740, 685, 1500, 1115), radius=30, outline=ORANGE, width=6)
    centered(d, (1120, 665), "프로토콜 효과 비교: 공통 row batcher", font(29, True), ORANGE)
    centered(d, (1100, 1230),
             "주의: FIFO depth 1/3/4 검증은 V1-flat 경로의 별도 실험이며, V1-row/V2 PPA top은 FIFO depth 0이다.",
             font(25), MUTED)
    save(img, "architecture_comparison.png")


if __name__ == "__main__":
    fairness_figure()
    payload_figure()
    ppa_figure()
    architecture_figure()
    print(f"AER_REPORT_FIGURES_PASS out={OUT}")
