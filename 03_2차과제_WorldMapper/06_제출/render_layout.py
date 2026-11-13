#!/usr/bin/env python3
"""Draw the placed and routed design from an Innovus DEF.

  python3 render_layout.py <design.def> <out.png> [--note "text"] [--bare]

--bare draws only the die (for a slide that has its own title and legend).

The DEF has no cell sizes (they are in the library LEF, which stays on the
server).  A cell type's width is taken as the smallest gap from one of its
instances to the next cell in the same row (exact wherever one instance
abuts its neighbour), at most MAX_CELL_UM.  Cells are coloured by the block named in the
instance (Genus keeps u_decoder / u_orientation / u_mapper in flattened
names), routes by metal layer, power stripes on top.
"""

from __future__ import annotations

import argparse
import re
import subprocess
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

MAX_CELL_UM = 6.0
BLOCKS = [  # (substring in the instance name, label, RGBA)
    ("u_decoder", "decoder", (255, 170, 60, 235)),
    ("u_orientation", "frame sync", (90, 220, 120, 235)),
    ("u_mapper", "mapper", (80, 160, 255, 235)),
]
OTHER = ("other (top, CTS, buffers)", (150, 160, 175, 200))
LAYERS = {
    "Metal1": (120, 130, 150, 90),
    "Metal2": (0, 200, 255, 120),
    "Metal3": (255, 90, 160, 120),
    "Metal4": (255, 205, 70, 140),
    "Metal5": (60, 230, 170, 170),
    "Metal6": (190, 110, 255, 190),
}


def font(size: int) -> ImageFont.ImageFont:
    try:
        path = subprocess.run(["fc-match", "-f", "%{file}", "NanumGothic:bold"],
                              capture_output=True, text=True, check=True).stdout
        return ImageFont.truetype(path, size)
    except (OSError, subprocess.CalledProcessError, FileNotFoundError):
        return ImageFont.load_default()


def section(text: str, name: str) -> str:
    m = re.search(rf"^{name}\s+\d+\s*;(.*?)^END {name}", text, re.S | re.M)
    return m.group(1) if m else ""


def parse(text: str):
    unit = int(re.search(r"UNITS DISTANCE MICRONS (\d+)", text).group(1))
    die = [int(v) for v in re.search(
        r"DIEAREA\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)\s*\(\s*(-?\d+)\s+(-?\d+)\s*\)", text).groups()]
    rows = [(int(x), int(y), int(n), int(step)) for x, y, n, step in re.findall(
        r"^ROW\s+\S+\s+\S+\s+(-?\d+)\s+(-?\d+)\s+\S+\s+DO\s+(\d+)\s+BY\s+1\s+STEP\s+(\d+)", text, re.M)]
    cells = [(name, master, int(x), int(y)) for name, master, x, y in re.findall(
        r"^-\s+(\S+)\s+(\S+).*?\+\s+(?:PLACED|FIXED)\s+\(\s*(-?\d+)\s+(-?\d+)\s*\)",
        section(text, "COMPONENTS"), re.S | re.M)]
    return unit, die, rows, cells, route_segments(section(text, "NETS")), \
        route_segments(section(text, "SPECIALNETS"))


def route_segments(block: str):
    """(layer, width or 0, p0, p1) for every wire in a NETS or SPECIALNETS block."""
    segs = []
    wire = re.compile(r"(?:ROUTED|NEW)\s+(Metal\d+)(?:\s+(\d+))?(?:\s+\+\s+SHAPE\s+\S+)?(.*?)"
                      r"(?=\bNEW\b|;|\+\s+(?:ROUTED|USE)|$)", re.S)
    pt = re.compile(r"\(\s*(\*|-?\d+)\s+(\*|-?\d+)(?:\s+-?\d+)?\s*\)")
    for m in wire.finditer(block):
        layer, width, last, pts = m.group(1), int(m.group(2) or 0), [None, None], []
        for raw in pt.findall(m.group(3)):
            xy = [last[i] if raw[i] == "*" else int(raw[i]) for i in (0, 1)]
            if None not in xy:
                pts.append(tuple(xy))
                last = xy
        segs += [(layer, width, a, b) for a, b in zip(pts, pts[1:])]
    return segs


def block_of(name: str) -> int:
    for i, (key, _, _) in enumerate(BLOCKS):
        if key in name:
            return i
    return -1


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("def_file", type=Path)
    ap.add_argument("out", type=Path)
    ap.add_argument("--note", default="")
    ap.add_argument("--bare", action="store_true")
    args = ap.parse_args()

    unit, (x0, y0, x1, y1), rows, cells, nets, power = parse(
        args.def_file.read_text(encoding="ascii", errors="ignore"))
    # gsclib045 rows are double-height sites, so the cell height is the
    # smallest step between placed cell rows, not the row pitch.
    row_ys = sorted({y for _, y, _, _ in rows})
    row_h = min((b - a for a, b in zip(row_ys, row_ys[1:])), default=unit * 2)
    ys = sorted({y for _, _, _, y in cells})
    cell_h = min((b - a for a, b in zip(ys, ys[1:])), default=row_h)

    W, H, margin, top, bottom = 1800, 1560, 70, 120, 150
    if args.bare:
        W, H, margin, top, bottom = 1400, 1400, 12, 12, 12
    scale = min((W - 2 * margin) / (x1 - x0), (H - top - bottom) / (y1 - y0))
    ox = (W - (x1 - x0) * scale) / 2
    oy = top + ((H - top - bottom) - (y1 - y0) * scale) / 2
    die_h = (y1 - y0) * scale

    def P(x: float, y: float):
        return ox + (x - x0) * scale, oy + die_h - (y - y0) * scale

    img = Image.new("RGB", (W, H), "#0b1220")
    d = ImageDraw.Draw(img, "RGBA")
    d.rectangle((*P(x0, y1), *P(x1, y0)), fill="#111c2e", outline="#d8e2f0", width=3)
    for x, y, n, step in rows:
        d.rectangle((*P(x, y + row_h), *P(x + n * step, y)), outline=(60, 75, 100, 120), width=1)

    max_w = MAX_CELL_UM * unit
    by_row = defaultdict(list)
    for name, master, x, y in cells:
        by_row[y].append((x, name, master))
    width = defaultdict(lambda: max_w)
    for items in by_row.values():
        items.sort()
        for (x, _, master), nxt in zip(items, items[1:]):
            if nxt[0] > x:
                width[master] = min(width[master], nxt[0] - x)
    counts = defaultdict(int)
    for y, items in by_row.items():
        for (x, name, master), nxt in zip(items, items[1:] + [(x + max_w, "", "")]):
            b = block_of(name)
            counts[b] += 1
            color = BLOCKS[b][2] if b >= 0 else OTHER[1]
            w = max(min(width[master], nxt[0] - x), unit * 0.2)
            d.rectangle((*P(x, y + cell_h), *P(x + w, y)), fill=color, outline=(11, 18, 32, 255))

    for layer, _, a, b in nets:
        d.line((*P(*a), *P(*b)), fill=LAYERS.get(layer, (200, 200, 200, 90)), width=1)
    for layer, width, a, b in power:
        color = LAYERS.get(layer, (255, 255, 255, 200))
        d.line((*P(*a), *P(*b)), fill=color[:3] + (min(255, color[3] + 60),),
               width=max(1, round(width * scale)))
    d.rectangle((*P(x0, y1), *P(x1, y0)), outline="#d8e2f0", width=3)

    um = lambda v: v / unit
    if not args.bare:
        d.text((margin, 28), "dvs_world_mapper_top  ·  gsclib045 post-route", font=font(36), fill="#f3f6fb")
        sub = f"die {um(x1 - x0):.1f} x {um(y1 - y0):.1f} um   ·   {len(cells):,} instances"
        if args.note:
            sub += "   ·   " + args.note
        d.text((margin, 76), sub, font=font(22), fill="#9fb0c6")

    if not args.bare:
        lx, ly = margin, H - bottom + 38
        for i, (_, label, color) in enumerate(BLOCKS):
            d.rectangle((lx, ly, lx + 26, ly + 22), fill=color)
            d.text((lx + 36, ly - 2), f"{label} ({counts[i]:,})", font=font(20), fill="#d6deea")
            lx += 300
        d.rectangle((lx, ly, lx + 26, ly + 22), fill=OTHER[1])
        d.text((lx + 36, ly - 2), f"{OTHER[0]} ({counts[-1]:,})", font=font(20), fill="#d6deea")
        lx, ly = margin, ly + 46
        for layer, color in LAYERS.items():
            d.line((lx, ly + 11, lx + 40, ly + 11), fill=color[:3] + (255,), width=5)
            d.text((lx + 50, ly - 1), layer, font=font(19), fill="#c2cddc")
            lx += 180

    args.out.parent.mkdir(parents=True, exist_ok=True)
    img.save(args.out, optimize=True)
    print(f"LAYOUT_PNG {args.out} cells={len(cells)} nets_segments={len(nets)} "
          f"power_segments={len(power)} " + " ".join(
              f"{BLOCKS[i][1] if i >= 0 else 'other'}={n}" for i, n in sorted(counts.items())))


if __name__ == "__main__":
    main()
