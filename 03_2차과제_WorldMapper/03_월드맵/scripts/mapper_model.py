#!/usr/bin/env python3
"""Bit-exact model of world_coord_mapper_3mul and the per-frame cfg table.

The RTL computes, with signed Q1.14 coefficients c and s,
  u = x - 480, v = y - 360
  p = c(u+v), q = (s-c)u, r = (s+c)v
  X = X0 + ((p - r + 2^13) >>> 14),  Y = Y0 + ((p + q + 2^13) >>> 14)
and drops events outside 0 <= X < 4096, 0 <= Y < 2048.  All RTL widths hold
these values without overflow for 16-bit coefficients and 10-bit pixels, so
int64 arithmetic with an arithmetic right shift is exact.
"""

from __future__ import annotations

import csv
from pathlib import Path

import numpy as np

SENSOR_CX, SENSOR_CY = 480, 360
WORLD_W, WORLD_H = 4096, 2048
FRAC_W = 14
CFG_FIELDS = ["gframe", "cos_q14", "sin_q14", "world_cx", "world_cy", "theta_deg"]


def to_q14(value) -> np.ndarray:
    """Nearest Q1.14 code, ties toward +inf (matches floor(v + 0.5))."""
    return np.floor(np.asarray(value, dtype=np.float64) * (1 << FRAC_W) + 0.5).astype(np.int64)


def map_rtl(x, y, cos_q14, sin_q14, world_cx, world_cy):
    u = np.asarray(x, dtype=np.int64) - SENSOR_CX
    v = np.asarray(y, dtype=np.int64) - SENSOR_CY
    c = np.asarray(cos_q14, dtype=np.int64)
    s = np.asarray(sin_q14, dtype=np.int64)
    p = c * (u + v)
    q = (s - c) * u
    r = (s + c) * v
    half = 1 << (FRAC_W - 1)
    wx = np.asarray(world_cx, dtype=np.int64) + ((p - r + half) >> FRAC_W)
    wy = np.asarray(world_cy, dtype=np.int64) + ((p + q + half) >> FRAC_W)
    valid = (wx >= 0) & (wx < WORLD_W) & (wy >= 0) & (wy < WORLD_H)
    return wx, wy, valid


def map_float(x, y, theta, world_cx, world_cy):
    """Continuous 2D rigid transform used as the independent reference."""
    u = np.asarray(x, dtype=np.float64) - SENSOR_CX
    v = np.asarray(y, dtype=np.float64) - SENSOR_CY
    c, s = np.cos(theta), np.sin(theta)
    return world_cx + c * u - s * v, world_cy + s * u + c * v


def pack(frame8, pol, wx, wy) -> np.ndarray:
    """Same 32-bit layout as the team golden file: frame|pol|y|x."""
    return ((np.asarray(frame8, dtype=np.uint32) & 0xFF) << 24) | \
        ((np.asarray(pol, dtype=np.uint32) & 1) << 23) | \
        ((np.asarray(wy, dtype=np.uint32) & 0x7FF) << 12) | \
        (np.asarray(wx, dtype=np.uint32) & 0xFFF)


def write_cfg(path: Path, gframes, theta_rad, world_cx, world_cy) -> dict[str, np.ndarray]:
    """Quantize a per-frame pose to RTL register values and save it as CSV."""
    theta_rad = np.asarray(theta_rad, dtype=np.float64)
    table = {
        "gframe": np.asarray(gframes, dtype=np.int64),
        "cos_q14": to_q14(np.cos(theta_rad)),
        "sin_q14": to_q14(np.sin(theta_rad)),
        "world_cx": np.clip(np.floor(np.asarray(world_cx) + 0.5), 0, WORLD_W - 1).astype(np.int64),
        "world_cy": np.clip(np.floor(np.asarray(world_cy) + 0.5), 0, WORLD_H - 1).astype(np.int64),
        "theta_deg": np.degrees(theta_rad),
    }
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="ascii") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(CFG_FIELDS)
        for row in zip(*(table[k] for k in CFG_FIELDS)):
            writer.writerow([*(int(v) for v in row[:5]), f"{row[5]:.6f}"])
    return table


def read_cfg(path: Path) -> dict[str, np.ndarray]:
    with Path(path).open(encoding="ascii") as handle:
        rows = list(csv.DictReader(handle))
    table = {k: np.array([int(r[k]) for r in rows], dtype=np.int64) for k in CFG_FIELDS[:5]}
    table["theta_deg"] = np.array([float(r["theta_deg"]) for r in rows])
    if np.any(np.diff(table["gframe"]) != 1):
        raise SystemExit(f"{path}: gframe column must be consecutive")
    return table


def cfg_for_events(table: dict[str, np.ndarray], gframe: np.ndarray):
    """Per-event register values; frames outside the table clamp to its ends."""
    index = np.clip(np.asarray(gframe, dtype=np.int64) - table["gframe"][0], 0,
                    len(table["gframe"]) - 1)
    return (table["cos_q14"][index], table["sin_q14"][index],
            table["world_cx"][index], table["world_cy"][index])


RESET_CFG = (16384, 0, 2048, 1024)


def read_applied(path: Path) -> dict[int, int]:
    """Frame -> frame whose orientation was applied (-1: reset orientation),
    as logged by the frame-sync harness."""
    with Path(path).open(encoding="ascii") as handle:
        return {int(r["gframe"]): int(r["applied_gframe"]) for r in csv.DictReader(handle)}


def map_events(events: dict, table: dict[str, np.ndarray] | None, chunk: int = 8_000_000,
               orphan_reset: bool = False, applied: dict[int, int] | None = None):
    """map_rtl over a whole decoded stream in chunks (a recording has ~9e7 events).

    table=None means the fixed 0-degree setting RESET_CFG.
    orphan_reset: events before the first COLUMN use RESET_CFG (frame-sync
        revision: the orientation register only changes at frame starts).
    applied: per-frame source frame of the orientation actually applied by the
        frame-sync revision (from read_applied); -1 selects RESET_CFG.
    Returns int32 world x/y and the in-range mask.
    """
    n = len(events["x"])
    wx = np.empty(n, dtype=np.int32)
    wy = np.empty(n, dtype=np.int32)
    valid = np.empty(n, dtype=bool)
    lut = None
    if applied:
        first = min(applied)
        lut = np.full(max(applied) - first + 1, -1, dtype=np.int64)
        for frame, source in applied.items():
            lut[frame - first] = source
    for start in range(0, n, chunk):
        sl = slice(start, start + chunk)
        if table is None:
            c, s, cx, cy = RESET_CFG
        else:
            frames = events["gframe"][sl].astype(np.int64)
            reset = np.zeros(len(frames), dtype=bool)
            if lut is not None:
                pos = np.clip(frames - first, 0, len(lut) - 1)
                frames = lut[pos]
                reset |= frames < 0
            if orphan_reset:
                reset |= ~events["ctx"][sl]
            c, s, cx, cy = cfg_for_events(table, np.where(reset, table["gframe"][0], frames))
            c = np.where(reset, RESET_CFG[0], c)
            s = np.where(reset, RESET_CFG[1], s)
            cx = np.where(reset, RESET_CFG[2], cx)
            cy = np.where(reset, RESET_CFG[3], cy)
        x, y, ok = map_rtl(events["x"][sl], events["y"][sl], c, s, cx, cy)
        wx[sl], wy[sl], valid[sl] = x, y, ok
    return wx, wy, valid
