#!/usr/bin/env python3
"""Check whether a recording is a pure rotation or contains camera translation.

For a camera turning about its optical centre the image motion does not depend
on scene depth: a yaw moves every row by the same amount (up to the small
(u/f)^2 perspective term, which depends on the column, not the row).  A camera
that translates moves near objects faster than far ones (parallax).  This
script measures the horizontal shift between event images a few frames apart
in horizontal bands (top / middle / bottom) and vertical bands (left / centre
/ right) with phase correlation, over many pairs, and reports the medians.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import cv2
import numpy as np

from delta_stream import decode, load_words
from tracker import SENSOR_H, SENSOR_W, _event_image


def shift(a: np.ndarray, b: np.ndarray) -> tuple[float, float, float]:
    win = cv2.createHanningWindow((a.shape[1], a.shape[0]), cv2.CV_32F)
    (dx, dy), response = cv2.phaseCorrelate(a, b, win)
    return dx, dy, response


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    parser.add_argument("--start", type=int, default=800, help="first frame, from recording start")
    parser.add_argument("--frames", type=int, default=1000)
    parser.add_argument("--window", type=int, default=8, help="frames per event image")
    parser.add_argument("--gap", type=int, default=16, help="frames between the two images")
    parser.add_argument("--bands", type=int, default=3)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()

    events = decode(load_words(args.stream))
    first = events["stats"]["first_gframe"] + args.start
    g = events["gframe"]
    keep = (g >= first) & (g < first + args.frames + args.gap + args.window) & \
        (events["x"] < SENSOR_W) & (events["y"] < SENSOR_H)
    x, y, g = events["x"][keep], events["y"][keep], g[keep]
    del events

    def image(f0: int) -> np.ndarray:
        sel = (g >= f0) & (g < f0 + args.window)
        return cv2.GaussianBlur(_event_image(x[sel], y[sel]), (9, 9), 1.5)

    rows = np.linspace(0, SENSOR_H, args.bands + 1).astype(int)
    cols = np.linspace(0, SENSOR_W, args.bands + 1).astype(int)
    res = {"row_band_dx": [[] for _ in range(args.bands)],
           "col_band_dx": [[] for _ in range(args.bands)], "full_dx": [], "full_dy": []}
    for f0 in range(first, first + args.frames, args.window):
        a, b = image(f0), image(f0 + args.gap)
        if a.sum() < 1e4 or b.sum() < 1e4:
            continue
        dx, dy, r = shift(a, b)
        if r < 0.05 or abs(dx) < 1.0:
            continue          # skip pairs with no clear motion
        res["full_dx"].append(dx)
        res["full_dy"].append(dy)
        for i in range(args.bands):
            res["row_band_dx"][i].append(shift(a[rows[i]:rows[i + 1]], b[rows[i]:rows[i + 1]])[0])
            res["col_band_dx"][i].append(shift(a[:, cols[i]:cols[i + 1]], b[:, cols[i]:cols[i + 1]])[0])

    full = np.array(res["full_dx"])
    summary = {
        "stream": args.stream.name,
        "pairs": int(len(full)),
        "frames": [args.start, args.start + args.frames],
        "gap_frames": args.gap,
        "median_dx_full": round(float(np.median(full)), 3) if len(full) else None,
        "median_dy_full": round(float(np.median(res["full_dy"])), 3) if len(full) else None,
        "row_bands_top_to_bottom": [],
        "col_bands_left_to_right": [],
    }
    for name, key in [("row_bands_top_to_bottom", "row_band_dx"), ("col_bands_left_to_right", "col_band_dx")]:
        for band in res[key]:
            band = np.array(band)
            ratio = band / full
            summary[name].append({"median_dx": round(float(np.median(band)), 3),
                                  "median_ratio_to_full": round(float(np.median(ratio)), 4),
                                  "iqr_ratio": [round(float(np.percentile(ratio, 25)), 4),
                                                round(float(np.percentile(ratio, 75)), 4)]})
    text = json.dumps(summary, indent=2)
    print(text)
    if args.out:
        args.out.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
