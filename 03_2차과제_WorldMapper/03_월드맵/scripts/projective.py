#!/usr/bin/env python3
"""Prototype of a 3-DOF rotation world mapper, for the model decision.

A sensor that only turns about a fixed point sees the ray d = (u, v, f),
u = x - 480, v = y - 360, rotated by its orientation R.  Pixel-to-world is
then depth independent and depends only on R and the focal length f:
  plane    X = f (Rd)x/(Rd)z,          Y = f (Rd)y/(Rd)z   (homography K R K^-1)
  cylinder X = f atan2((Rd)x, (Rd)z),  Y = f (Rd)y/hypot((Rd)x, (Rd)z)
With R a pure roll the plane form reduces to the current RTL rotation.  The
cylinder turns any yaw into a pure horizontal shift, which a wide pan needs.

This script tracks R (frame-to-map, Powell on normalized correlation),
optionally searches f, and renders the world map in floating point.  It is
not bit-exact hardware; it shows what a rotation-based mapper would deliver
on the same recordings.
"""

from __future__ import annotations

import argparse
import csv
import json
import time
from pathlib import Path

import cv2
import numpy as np
from scipy.optimize import minimize
from scipy.spatial.transform import Rotation, Slerp

from delta_stream import decode, frame_times, load_words
from mapper_model import WORLD_H, WORLD_W
from tracker import SENSOR_H, SENSOR_W, _event_image, _ncc, window_edges
from worldmap import bbox, render


def project(rays: np.ndarray, rot: np.ndarray, f: float, surface: str):
    """World-surface coordinates of camera rays (3, n); returns x, y, ok."""
    w = rot @ rays
    if surface == "plane":
        ok = w[2] > 1e-6
        z = np.where(ok, w[2], 1.0)
        return f * w[0] / z, f * w[1] / z, ok
    rho = np.hypot(w[0], w[2])
    ok = rho > 1e-6
    return f * np.arctan2(w[0], w[2]), f * w[1] / np.where(ok, rho, 1.0), ok


def pixel_rays(x, y, f: float) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    return np.stack([x - 480.0, np.asarray(y, dtype=np.float64) - 360.0, np.full_like(x, f)])


def track_projective(events: dict, f: float, surface: str = "cylinder", window: int = 4,
                     max_window: int = 16, sigma: float = 3.0, canvas_scale: int = 2,
                     min_events: int = 2000, max_step_deg: float = 3.0, maxfev: int = 200,
                     downsample: int = 4, progress: bool = False):
    """Frame-to-map tracking of a 3-DOF rotation.

    The map is kept pre-blurred (blur is linear, so each window's splat is
    blurred in its own bounding box and added).  For every window the map is
    sampled through the predicted rotation on a coarse sensor grid (every
    `downsample` pixels), and Powell's method finds the rotation increment
    that maximizes the normalized correlation with the window's event image.
    """
    x = events["x"].astype(np.int64)
    y = events["y"].astype(np.int64)
    g = events["gframe"].astype(np.int64)
    keep = (x < SENSOR_W) & (y < SENSOR_H)
    x, y, g = x[keep], y[keep], g[keep]
    if np.any(np.diff(g) < 0):
        order = np.argsort(g, kind="stable")
        x, y, g = x[order], y[order], g[order]
    first, last = int(g[0]), int(g[-1])
    edges = window_edges(g, first, last, window, max_window, None)
    bounds = np.searchsorted(g, edges)
    cw, ch = WORLD_W * canvas_scale, WORLD_H * canvas_scale
    ox, oy = cw / 2, ch / 2
    blurred = np.zeros((ch, cw), dtype=np.float32)
    ksize = int(6 * sigma) | 1
    ds = downsample
    hw, hh = SENSOR_W // ds, SENSOR_H // ds
    gx, gy = np.meshgrid(np.arange(hw) * ds + (ds - 1) / 2, np.arange(hh) * ds + (ds - 1) / 2)
    grid_rays = pixel_rays(gx.ravel(), gy.ravel(), f).astype(np.float32)

    def render(rot):
        px, py, ok = project(grid_rays, rot.astype(np.float32), f, surface)
        mx = np.where(ok, px + ox, -1).astype(np.float32).reshape(hh, hw)
        my = np.where(ok, py + oy, -1).astype(np.float32).reshape(hh, hw)
        return cv2.remap(blurred, mx, my, cv2.INTER_LINEAR, borderValue=0)

    rots, scores, centers = [], [], []
    r_prev = r_prev2 = None
    for k in range(len(edges) - 1):
        lo, hi = bounds[k], bounds[k + 1]
        if hi <= lo:
            continue
        score = np.nan
        if r_prev is None:
            r_k = np.eye(3)
        else:
            r_pred = r_prev @ (r_prev2.T @ r_prev) if r_prev2 is not None else r_prev
            u_, _, vt_ = np.linalg.svd(r_pred)
            r_pred = u_ @ vt_
            r_k = r_pred
            if hi - lo >= min_events:
                img = _event_image(x[lo:hi] // ds, y[lo:hi] // ds, (hh, hw))
                small_k = int(6 * sigma / ds) | 1
                img = cv2.GaussianBlur(img, (small_k, small_k), sigma / ds)
                ref0 = render(r_pred)
                thr = 1e-3 * max(float(ref0.max()), 1e-9)
                if (ref0 > thr).mean() > 0.05:
                    def cost(w):
                        ref = render(r_pred @ Rotation.from_rotvec(w).as_matrix())
                        val = _ncc(img, ref, ref > thr)
                        return 1.0 if np.isnan(val) else -val
                    # Initial Powell steps of ~0.06 deg; the default unit step is a radian.
                    res = minimize(cost, np.zeros(3), method="Powell",
                                   options={"xtol": 1e-6, "ftol": 1e-7, "maxfev": maxfev,
                                            "direc": np.eye(3) * 1e-3})
                    if np.degrees(np.linalg.norm(res.x)) <= max_step_deg:
                        r_k = r_pred @ Rotation.from_rotvec(res.x).as_matrix()
                        score = -float(res.fun)
        # Splat the window into a local buffer, blur it, add it to the map.
        px, py, ok = project(pixel_rays(x[lo:hi], y[lo:hi], f), r_k, f, surface)
        ix = np.rint(px[ok] + ox).astype(np.int64)
        iy = np.rint(py[ok] + oy).astype(np.int64)
        inside = (ix >= 0) & (ix < cw) & (iy >= 0) & (iy < ch)
        ix, iy = ix[inside], iy[inside]
        if len(ix):
            x0, x1 = max(ix.min() - ksize, 0), min(ix.max() + ksize + 1, cw)
            y0, y1 = max(iy.min() - ksize, 0), min(iy.max() + ksize + 1, ch)
            local = np.zeros((y1 - y0, x1 - x0), dtype=np.float32)
            np.add.at(local.reshape(-1), (iy - y0) * (x1 - x0) + (ix - x0), 1.0)
            blurred[y0:y1, x0:x1] += cv2.GaussianBlur(local, (ksize, ksize), sigma)
        rots.append(r_k)
        scores.append(score)
        centers.append((edges[k] + edges[k + 1] - 1) / 2)
        r_prev2, r_prev = r_prev, r_k
        if progress and k % 50 == 0:
            ypr = Rotation.from_matrix(r_k).as_euler("yxz", degrees=True)
            print(f"  f={f:.0f} window {k:4d}/{len(edges) - 1} frame {edges[k]} "
                  f"yaw/pitch/roll={ypr.round(3)} corr={score:.3f}", flush=True)
    frames = np.arange(first, last + 1)
    centers = np.array(centers)
    slerp = Slerp(centers, Rotation.from_matrix(np.array(rots)))
    per_frame = slerp(np.clip(frames, centers[0], centers[-1])).as_matrix()
    return frames, per_frame, centers, np.array(scores)


def map_projective(events: dict, frames: np.ndarray, rots: np.ndarray, f: float, surface: str,
                   step: int = 2_000_000):
    """Accumulate ON/OFF world counts chunk by chunk (a recording has ~9e7
    events, so full-size float arrays would not fit next to the decoded
    stream).  The swept footprint is re-centred in the 4096 x 2048 world using
    a subsample first."""
    idx_all = events["gframe"]
    n = len(idx_all)

    def world(sl):
        idx = np.clip(idx_all[sl].astype(np.int64) - frames[0], 0, len(frames) - 1)
        rays = pixel_rays(events["x"][sl], events["y"][sl], f)
        w = np.einsum("nij,jn->in", rots[idx], rays)
        if surface == "plane":
            ok = w[2] > 1e-6
            z = np.where(ok, w[2], 1.0)
            return f * w[0] / z, f * w[1] / z, ok
        rho = np.hypot(w[0], w[2])
        ok = rho > 1e-6
        return f * np.arctan2(w[0], w[2]), f * w[1] / np.where(ok, rho, 1.0), ok

    sample = slice(None, None, max(1, n // 2_000_000))
    xs, ys, ok = world(sample)
    cx = (np.percentile(xs[ok], 0.1) + np.percentile(xs[ok], 99.9)) / 2
    cy = (np.percentile(ys[ok], 0.1) + np.percentile(ys[ok], 99.9)) / 2
    size = WORLD_W * WORLD_H
    on = np.zeros(size, dtype=np.int64)
    off = np.zeros(size, dtype=np.int64)
    mapped = 0
    for s in range(0, n, step):
        sl = slice(s, s + step)
        px, py, ok = world(sl)
        wx = np.rint(px - cx + WORLD_W / 2).astype(np.int64)
        wy = np.rint(py - cy + WORLD_H / 2).astype(np.int64)
        valid = ok & (wx >= 0) & (wx < WORLD_W) & (wy >= 0) & (wy < WORLD_H)
        index = wy[valid] * WORLD_W + wx[valid]
        pol = events["pol"][sl][valid]
        on += np.bincount(index[pol == 1], minlength=size)
        off += np.bincount(index[pol == 0], minlength=size)
        mapped += int(valid.sum())
    return on.reshape(WORLD_H, WORLD_W), off.reshape(WORLD_H, WORLD_W), mapped


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    parser.add_argument("--name")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parents[1] / "results")
    parser.add_argument("--surface", choices=["cylinder", "plane"], default="cylinder")
    parser.add_argument("--f", type=float, help="focal length in pixels (skip the search)")
    parser.add_argument("--f-grid", default="500,650,800,1000,1250,1600",
                        help="coarse candidate focal lengths for the search")
    parser.add_argument("--search-frames", type=int, default=800,
                        help="frames used to score each focal length")
    parser.add_argument("--search-start", type=int, default=0,
                        help="first search frame, counted from the start of the recording "
                             "(pick a segment with large rotation; f is unobservable without it)")
    args = parser.parse_args()

    name = (args.name or args.stream.stem) + f"_{args.surface}"
    out = args.out_dir / name
    out.mkdir(parents=True, exist_ok=True)
    words = load_words(args.stream)
    events = decode(words)
    times = frame_times(words)
    rate = (len(times) - 1) / (times[-1] - times[0]) if len(times) > 1 else 1293.0

    search = []
    if args.f is None:
        first = events["stats"]["first_gframe"] + args.search_start
        sub_keep = (events["gframe"] >= first) & (events["gframe"] < first + args.search_frames)
        sub = {k: v[sub_keep] for k, v in events.items() if isinstance(v, np.ndarray)}

        def score(f: float) -> float:
            t0 = time.time()
            _, _, _, s = track_projective(sub, f, args.surface)
            med = float(np.nanmedian(s))
            search.append({"f": round(f, 1), "median_window_to_map_corr": round(med, 4)})
            print(f"[{name}] f={f:7.1f} median corr={med:.4f} ({time.time() - t0:.1f}s)", flush=True)
            return med

        coarse = [float(s) for s in args.f_grid.split(",")]
        best = max(coarse, key=score)
        for f in (best * 0.9, best * 1.1):
            score(f)
        # Parabola through the three best points of the (unimodal) curve.
        top = sorted(search, key=lambda r: -r["median_window_to_map_corr"])[:3]
        fs = np.array([r["f"] for r in top])
        cs = np.array([r["median_window_to_map_corr"] for r in top])
        a, b, _ = np.polyfit(fs, cs, 2)
        f_best = float(-b / (2 * a)) if a < 0 else float(fs[0])
        f_best = float(np.clip(f_best, fs.min(), fs.max()))
        print(f"[{name}] focal estimate f={f_best:.1f} px", flush=True)
    else:
        f_best = args.f

    t0 = time.time()
    frames, rots, centers, scores = track_projective(events, f_best, args.surface, progress=True)
    print(f"[{name}] tracked {len(centers)} windows in {time.time() - t0:.1f}s", flush=True)
    on, off, mapped = map_projective(events, frames, rots, f_best, args.surface)
    r0, r1, c0, c1 = bbox(on + off)
    render(on[r0:r1, c0:c1], off[r0:r1, c0:c1]).save(out / f"{name}_worldmap.png")

    ypr = Rotation.from_matrix(rots).as_euler("yxz", degrees=True)
    ypr[:, 0] = np.degrees(np.unwrap(np.radians(ypr[:, 0])))
    with (out / f"{name}_pose.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["gframe", "yaw_deg", "pitch_deg", "roll_deg"])
        for gf, (yaw, pitch, roll) in zip(frames, ypr):
            writer.writerow([int(gf), f"{yaw:.5f}", f"{pitch:.5f}", f"{roll:.5f}"])
    summary = {
        "stream": args.stream.name,
        "surface": args.surface,
        "focal_px": round(f_best, 1),
        "horizontal_fov_deg": round(float(np.degrees(2 * np.arctan(480.0 / f_best))), 2),
        "focal_search": search,
        "focal_search_frames": [args.search_start, args.search_start + args.search_frames],
        "frame_rate_hz": round(float(rate), 2),
        "events": int(len(events["x"])),
        "mapped": mapped,
        "yaw_deg_range": [round(float(ypr[:, 0].min()), 3), round(float(ypr[:, 0].max()), 3)],
        "pitch_deg_range": [round(float(ypr[:, 1].min()), 3), round(float(ypr[:, 1].max()), 3)],
        "roll_deg_range": [round(float(ypr[:, 2].min()), 3), round(float(ypr[:, 2].max()), 3)],
        "window_to_map_corr_median": round(float(np.nanmedian(scores)), 4),
        "world_bbox_rows_cols": [int(r0), int(r1), int(c0), int(c1)],
    }
    (out / f"{name}_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
