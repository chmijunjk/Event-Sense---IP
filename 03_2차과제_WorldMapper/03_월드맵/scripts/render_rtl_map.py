#!/usr/bin/env python3
"""Render the world map accumulated from the RTL's own memory write requests.

Input is the --map file of the Verilator harness: 4096 x 2048 uint32 ON
counts followed by the same for OFF, indexed by mem_addr = {world_y, world_x}.
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np

from mapper_model import WORLD_H, WORLD_W
from worldmap import bbox, render


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("map", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--compare", type=Path, help="worldmap.py PNG to check pixel equality")
    args = parser.parse_args()

    counts = np.fromfile(args.map, dtype="<u4")
    if counts.size != 2 * WORLD_W * WORLD_H:
        raise SystemExit(f"{args.map}: unexpected size {counts.size}")
    on = counts[: WORLD_W * WORLD_H].reshape(WORLD_H, WORLD_W)
    off = counts[WORLD_W * WORLD_H:].reshape(WORLD_H, WORLD_W)
    r0, r1, c0, c1 = bbox(on + off)
    image = render(on[r0:r1, c0:c1], off[r0:r1, c0:c1])
    image.save(args.out)
    print(f"RTL_MAP writes={int(on.sum() + off.sum())} bbox_rows={r0}:{r1} bbox_cols={c0}:{c1} -> {args.out}")
    if args.compare:
        from PIL import Image

        same = np.array_equal(np.asarray(Image.open(args.compare).convert("RGB")), np.asarray(image))
        print(f"RTL_MAP_EQUALS_MODEL_IMAGE={same}")


if __name__ == "__main__":
    main()
