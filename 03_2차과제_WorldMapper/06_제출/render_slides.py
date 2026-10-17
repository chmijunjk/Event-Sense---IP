#!/usr/bin/env python3
"""Export the block-diagram slides of the deck as PNG for 02_회로도.

  python3 render_slides.py                 # img/블록도_*.png
  python3 render_slides.py --all <dir>     # every slide, for checking the deck
"""

from __future__ import annotations

import argparse
import subprocess
import tempfile
from pathlib import Path

from lo_pdf import to_pdf

HERE = Path(__file__).resolve().parent
DECK = HERE.parent / "05_발표자료" / "NEXUS_2차_발표.pptx"
DIAGRAMS = {
    4: "블록도_1_시스템구조",
    6: "블록도_2_좌표변환_데이터패스",
    12: "블록도_3_프레임동기_방향레지스터",
    14: "블록도_4_면적축소_프레임교체",
}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", type=Path, help="write every slide as slide-NN.png into this folder")
    ap.add_argument("--dpi", type=int, default=144)
    args = ap.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        pdf = to_pdf(DECK, Path(tmp))
        if args.all:
            args.all.mkdir(parents=True, exist_ok=True)
            subprocess.run(["pdftoppm", "-r", str(args.dpi), "-png", str(pdf), str(args.all / "slide")], check=True)
            print("SLIDES", args.all)
            return
        (HERE / "img").mkdir(exist_ok=True)
        for page, name in DIAGRAMS.items():
            subprocess.run(["pdftoppm", "-r", str(args.dpi), "-png", "-f", str(page), "-l", str(page),
                            "-singlefile", str(pdf), str(HERE / "img" / name)], check=True)
            print("PNG", f"img/{name}.png")


if __name__ == "__main__":
    main()
