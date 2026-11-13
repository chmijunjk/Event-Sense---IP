#!/usr/bin/env python3
"""Synthetic DELTA recordings with known orientation, for validating the tracker.

A random textured world is viewed by a 960 x 720 sensor whose pose follows a
known trajectory.  A frame-based DVS model (one event per pixel per frame when
the log intensity moves by more than the contrast threshold) produces events
that are packed into DELTA words (COLUMN + SGROUP + TIMESTAMP + FRAME_END).

  roll : rotation about a point near the sensor centre (2D model is exact)
  pan  : planar translation of the view (2D model is exact)
  yaw  : pinhole camera turning about its vertical axis (2D model is NOT exact;
         used to measure what the current RTL model loses on a real pan)
"""

from __future__ import annotations

import argparse
import csv
from pathlib import Path

import cv2
import numpy as np

from tracker import SENSOR_H, SENSOR_W, pose_matrix

FRAME_RATE = 1293.0


def make_world(width: int, height: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    img = np.full((height, width), 0.45, dtype=np.float32)
    for _ in range(width * height // 6000):
        kind = rng.integers(3)
        color = float(rng.uniform(0.05, 1.0))
        x, y = int(rng.integers(width)), int(rng.integers(height))
        size = int(rng.integers(6, 90))
        if kind == 0:
            cv2.rectangle(img, (x, y), (x + size, y + int(rng.integers(6, 90))), color, -1)
        elif kind == 1:
            cv2.circle(img, (x, y), size // 2, color, -1)
        else:
            cv2.line(img, (x, y), (x + int(rng.integers(-150, 150)), y + int(rng.integers(-150, 150))),
                     color, int(rng.integers(2, 8)))
    return cv2.GaussianBlur(img, (5, 5), 1.0)


def trajectory(kind: str, frames: int):
    t = np.linspace(0.0, 1.0, frames)
    ease = 0.5 - 0.5 * np.cos(np.pi * t)
    if kind == "roll":
        theta = np.radians(40.0) * ease
        # Rotation about (510, 340) instead of the sensor centre.
        pivot = np.array([510.0, 340.0])
        center = np.array([480.0, 360.0])
        world_pivot = np.array([2048.0, 1024.0])
        x0, y0 = [], []
        for th in theta:
            c, s = np.cos(th), np.sin(th)
            p = world_pivot + np.array([[c, -s], [s, c]]) @ (center - pivot)
            x0.append(p[0])
            y0.append(p[1])
        return theta, np.array(x0), np.array(y0)
    if kind == "pan":
        return np.zeros(frames), 2048.0 - 450.0 + 900.0 * ease, 1024.0 + 25.0 * np.sin(2 * np.pi * t)
    raise ValueError(kind)


def render_view(world: np.ndarray, kind: str, k: int, traj, focal: float) -> np.ndarray:
    if kind == "yaw":
        yaw = traj[k]
        # Planar world = reference image plane: x_w = f tan(atan(u/f) + yaw) per row.
        u, v = np.meshgrid(np.arange(SENSOR_W) - 480.0, np.arange(SENSOR_H) - 360.0)
        cy, sy = np.cos(yaw), np.sin(yaw)
        denom = -u * sy + focal * cy
        map_x = (focal * (u * cy + focal * sy) / denom + 2048.0).astype(np.float32)
        map_y = (focal * v / denom + 1024.0).astype(np.float32)
        return cv2.remap(world, map_x, map_y, cv2.INTER_LINEAR, borderValue=0.45)
    theta, x0, y0 = traj
    a = pose_matrix(theta[k], x0[k], y0[k])
    return cv2.warpAffine(world, a[:2], (SENSOR_W, SENSOR_H),
                          flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP, borderValue=0.45)


def encode_frame(frame8: int, x: np.ndarray, y: np.ndarray, pol: np.ndarray) -> list[int]:
    words = []
    key = x.astype(np.int64) * 128 + (y // 8)
    order = np.lexsort((y, key))
    key, y, pol, x = key[order], y[order], pol[order], x[order]
    uniq, start = np.unique(key, return_index=True)
    bit = (1 << (y % 8)).astype(np.int64)
    on = np.bitwise_or.reduceat(np.where(pol == 1, bit, 0), start) if len(start) else []
    off = np.bitwise_or.reduceat(np.where(pol == 0, bit, 0), start) if len(start) else []
    last_col = -1
    for kk, m_on, m_off in zip(uniq, on, off):
        col, grp = int(kk // 128), int(kk % 128)
        if col != last_col:
            words.append((1 << 26) | (frame8 << 11) | col)
            last_col = col
        words.append((1 << 31) | (grp << 18) | (int(m_off) << 8) | int(m_on))
    return words


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("kind", choices=["roll", "pan", "yaw"])
    parser.add_argument("--frames", type=int, default=600)
    parser.add_argument("--threshold", type=float, default=0.15)
    parser.add_argument("--noise", type=float, default=2e-4, help="noise events per pixel-frame")
    parser.add_argument("--focal", type=float, default=831.0, help="yaw only: focal length [px]")
    parser.add_argument("--yaw-deg", type=float, default=30.0, help="yaw only: total pan angle")
    parser.add_argument("--seed", type=int, default=3)
    parser.add_argument("--out", type=Path, required=True, help="output .dvs path")
    args = parser.parse_args()

    rng = np.random.default_rng(args.seed)
    world = make_world(4096, 2048, args.seed)
    if args.kind == "yaw":
        t = np.linspace(0.0, 1.0, args.frames)
        traj = np.radians(args.yaw_deg) * (0.5 - 0.5 * np.cos(np.pi * t)) - np.radians(args.yaw_deg) / 2
    else:
        traj = trajectory(args.kind, args.frames)

    words: list[int] = []
    ref = np.log(render_view(world, args.kind, 0, traj, args.focal) + 0.02)
    first_frame8 = 40
    total = 0
    for k in range(1, args.frames):
        frame8 = (first_frame8 + k) & 0xFF
        level = np.log(render_view(world, args.kind, k, traj, args.focal) + 0.02)
        diff = level - ref
        on = diff >= args.threshold
        off = diff <= -args.threshold
        ref[on | off] = level[on | off]
        noise = rng.random(level.shape) < args.noise
        pol_noise = rng.random(level.shape) < 0.5
        on |= noise & pol_noise & ~off
        off |= noise & ~pol_noise & ~on
        yy, xx = np.nonzero(on | off)
        pol = on[yy, xx].astype(np.int64)
        stamp_us = int(round(k * 1e6 / FRAME_RATE))
        words += [(2 << 26) | (stamp_us // 1000), (2 << 26) | (1 << 23) | (stamp_us % 1000)]
        words += encode_frame(frame8, xx, yy, pol)
        words.append((3 << 26) | frame8)
        total += len(xx)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    np.array(words, dtype=np.uint32).astype(">u4").tofile(args.out)

    truth = args.out.with_suffix(".truth.csv")
    with truth.open("w", newline="") as handle:
        writer = csv.writer(handle)
        if args.kind == "yaw":
            writer.writerow(["gframe", "yaw_deg"])
            for k in range(1, args.frames):
                writer.writerow([first_frame8 + k, f"{np.degrees(traj[k]):.6f}"])
        else:
            writer.writerow(["gframe", "theta_deg", "x0", "y0"])
            for k in range(1, args.frames):
                writer.writerow([first_frame8 + k, f"{np.degrees(traj[0][k]):.6f}",
                                 f"{traj[1][k]:.4f}", f"{traj[2][k]:.4f}"])
    print(f"SYNTH {args.kind}: frames={args.frames - 1} words={len(words)} events={total} -> {args.out}")


if __name__ == "__main__":
    main()
