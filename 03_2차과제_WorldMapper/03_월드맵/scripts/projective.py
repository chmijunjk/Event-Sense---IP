#!/usr/bin/env python3
"""Prototype of a projective (homography) world mapper, for the model decision.

A sensor that only turns about a fixed point sees the world through
    [X, Y, 1] ~ K R K^-1 [u, v, 1],   u = x - 480, v = y - 360,  K = diag(f, f, 1)
so pixel-to-world is depth independent.  With R a pure roll this reduces to
the current RTL rotation; yaw and pitch need the division by (R d)_z.  This
script tracks a full 3-DOF rotation (ECC homography projected onto SO(3)),
optionally searches the focal length f, and renders the world map with the
floating-point model.  It is not bit-exact hardware; it shows what the
projective option would deliver on the same recordings.
"""

from __future__ import annotations

import argparse
import csv
import json
import time
from pathlib import Path

import cv2
import numpy as np
from scipy.spatial.transform import Rotation, Slerp

from delta_stream import decode, frame_times, load_words
from mapper_model import WORLD_H, WORLD_W
from tracker import SENSOR_H, SENSOR_W, _event_image, _ncc, window_edges
from worldmap import accumulate, bbox, render

CENTER = np.array([[1.0, 0, -480.0], [0, 1.0, -360.0], [0, 0, 1.0]])


def pixel_to_plane(rot: np.ndarray, f: float, origin) -> np.ndarray:
    """3x3 map from sensor pixel (x, y, 1) to canvas pixel of the world plane."""
    k = np.diag([f, f, 1.0])
    o = np.array([[1.0, 0, origin[0]], [0, 1.0, origin[1]], [0, 0, 1.0]])
    return o @ k @ rot @ np.linalg.inv(k) @ CENTER


def plane_to_rotation(m: np.ndarray, f: float, origin) -> np.ndarray:
    k = np.diag([f, f, 1.0])
    o = np.array([[1.0, 0, origin[0]], [0, 1.0, origin[1]], [0, 0, 1.0]])
    r = np.linalg.inv(k) @ np.linalg.inv(o) @ m @ np.linalg.inv(CENTER) @ k
    if np.linalg.det(r) < 0:
        r = -r
    u, _, vt = np.linalg.svd(r)
    rot = u @ vt
    if np.linalg.det(rot) < 0:
        u[:, -1] *= -1
        rot = u @ vt
    return rot


def track_projective(events: dict, f: float, window: int = 4, max_window: int = 16,
                     sigma: float = 2.0, canvas_scale: int = 2, min_events: int = 2000,
                     max_step_deg: float = 3.0, progress: bool = False):
    """Frame-to-map tracking with a 3-DOF rotation optimized directly.

    The map is kept pre-blurred (blur is linear, so each window's splat is
    blurred in its own bounding box and added), rendered into a half-resolution
    sensor view, and the rotation increment that maximizes the normalized
    correlation with the window's event image is found with Powell's method.
    """
    from scipy.optimize import minimize

    x = events["x"].astype(np.int64)
    y = events["y"].astype(np.int64)
    g = events["gframe"].astype(np.int64)
    keep = (x < SENSOR_W) & (y < SENSOR_H)
    x, y, g = x[keep], y[keep], g[keep]
    order = np.argsort(g, kind="stable")
    x, y, g = x[order], y[order], g[order]
    first, last = int(g[0]), int(g[-1])
    edges = window_edges(g, first, last, window, max_window, None)
    bounds = np.searchsorted(g, edges)
    cw, ch = WORLD_W * canvas_scale, WORLD_H * canvas_scale
    origin = (cw / 2, ch / 2)
    blurred = np.zeros((ch, cw), dtype=np.float32)
    ksize = int(6 * sigma) | 1
    half = np.diag([0.5, 0.5, 1.0])
    hw, hh = SENSOR_W // 2, SENSOR_H // 2

    def render(rot):
        m = pixel_to_plane(rot, f, origin) @ np.linalg.inv(half)
        return cv2.warpPerspective(blurred, m, (hw, hh),
                                   flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)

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
                img = _event_image(x[lo:hi] // 2, y[lo:hi] // 2, (hh, hw))
                img = cv2.GaussianBlur(img, (ksize, ksize), sigma / 2)
                ref0 = render(r_pred)
                thr = 1e-3 * max(float(ref0.max()), 1e-9)
                if (ref0 > thr).mean() > 0.05:
                    def cost(w):
                        ref = render(r_pred @ Rotation.from_rotvec(w).as_matrix())
                        val = _ncc(img, ref, ref > thr)
                        return 1.0 if np.isnan(val) else -val
                    # Initial Powell steps of ~0.06 deg; the default unit step is a radian.
                    res = minimize(cost, np.zeros(3), method="Powell",
                                   options={"xtol": 1e-6, "ftol": 1e-7, "maxfev": 400,
                                            "direc": np.eye(3) * 1e-3})
                    if np.degrees(np.linalg.norm(res.x)) <= max_step_deg:
                        r_k = r_pred @ Rotation.from_rotvec(res.x).as_matrix()
                        score = -float(res.fun)
        # Splat the window into a local buffer, blur it, add it to the map.
        pts = pixel_to_plane(r_k, f, origin) @ np.vstack([x[lo:hi], y[lo:hi], np.ones(hi - lo)])
        ok = pts[2] > 1e-6
        ix = np.rint(pts[0, ok] / pts[2, ok]).astype(np.int64)
        iy = np.rint(pts[1, ok] / pts[2, ok]).astype(np.int64)
        inside = (ix >= 0) & (ix < cw) & (iy >= 0) & (iy < ch)
        ix, iy = ix[inside], iy[inside]
        if len(ix):
            pad = ksize
            x0, x1 = max(ix.min() - pad, 0), min(ix.max() + pad + 1, cw)
            y0, y1 = max(iy.min() - pad, 0), min(iy.max() + pad + 1, ch)
            local = np.zeros((y1 - y0, x1 - x0), dtype=np.float32)
            np.add.at(local.reshape(-1), (iy - y0) * (x1 - x0) + (ix - x0), 1.0)
            blurred[y0:y1, x0:x1] += cv2.GaussianBlur(local, (ksize, ksize), sigma)
        rots.append(r_k)
        scores.append(score)
        centers.append((edges[k] + edges[k + 1] - 1) / 2)
        r_prev2, r_prev = r_prev, r_k
        if progress and k % 50 == 0:
            ypr = Rotation.from_matrix(r_k).as_euler("yxz", degrees=True)
            print(f"  f={f:.0f} window {k:4d} frame {edges[k]} yaw/pitch/roll={ypr.round(3)} ecc={score:.3f}",
                  flush=True)
    frames = np.arange(first, last + 1)
    centers = np.array(centers)
    slerp = Slerp(centers, Rotation.from_matrix(np.array(rots)))
    per_frame = slerp(np.clip(frames, centers[0], centers[-1])).as_matrix()
    return frames, per_frame, centers, np.array(scores)


def map_projective(events: dict, frames: np.ndarray, rots: np.ndarray, f: float):
    """World coordinates for every event; the world plane is re-centred."""
    idx = np.clip(events["gframe"].astype(np.int64) - frames[0], 0, len(frames) - 1)
    u = events["x"].astype(np.float64) - 480.0
    v = events["y"].astype(np.float64) - 360.0
    d = np.stack([u, v, np.full_like(u, f)])
    out_x = np.empty_like(u)
    out_y = np.empty_like(u)
    ok = np.zeros(len(u), dtype=bool)
    step = 4_000_000
    for s in range(0, len(u), step):
        r = rots[idx[s:s + step]]                      # (n, 3, 3)
        w = np.einsum("nij,jn->in", r, d[:, s:s + step])
        good = w[2] > 1e-6
        out_x[s:s + step] = np.where(good, f * w[0] / np.where(good, w[2], 1), 0)
        out_y[s:s + step] = np.where(good, f * w[1] / np.where(good, w[2], 1), 0)
        ok[s:s + step] = good
    # Centre the swept footprint in the 4096 x 2048 world.
    sample = slice(None, None, max(1, len(u) // 2_000_000))
    xs, ys = out_x[sample][ok[sample]], out_y[sample][ok[sample]]
    cx = (np.percentile(xs, 0.1) + np.percentile(xs, 99.9)) / 2
    cy = (np.percentile(ys, 0.1) + np.percentile(ys, 99.9)) / 2
    wx = np.rint(out_x - cx + WORLD_W / 2).astype(np.int64)
    wy = np.rint(out_y - cy + WORLD_H / 2).astype(np.int64)
    valid = ok & (wx >= 0) & (wx < WORLD_W) & (wy >= 0) & (wy < WORLD_H)
    return wx, wy, valid


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    parser.add_argument("--name")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parents[1] / "results")
    parser.add_argument("--f", type=float, help="focal length in pixels (skip the search)")
    parser.add_argument("--f-grid", default="500,600,700,800,900,1000,1200,1400",
                        help="candidate focal lengths for the search")
    parser.add_argument("--search-frames", type=int, default=800,
                        help="frames used to score each focal length")
    args = parser.parse_args()

    name = (args.name or args.stream.stem) + "_projective"
    out = args.out_dir / name
    out.mkdir(parents=True, exist_ok=True)
    words = load_words(args.stream)
    events = decode(words)
    times = frame_times(words)
    rate = (len(times) - 1) / (times[-1] - times[0]) if len(times) > 1 else 1293.0

    search = []
    if args.f is None:
        first = events["stats"]["first_gframe"]
        sub_keep = events["gframe"] < first + args.search_frames
        sub = {k: v[sub_keep] for k, v in events.items() if isinstance(v, np.ndarray)}

        def score(f: float) -> float:
            t0 = time.time()
            _, _, _, s = track_projective(sub, f)
            med = float(np.nanmedian(s))
            search.append({"f": round(f, 1), "median_window_to_map_corr": round(med, 4)})
            print(f"[{name}] f={f:7.1f} median corr={med:.4f} ({time.time() - t0:.1f}s)", flush=True)
            return med

        coarse = [float(s) for s in args.f_grid.split(",")]
        best = max(coarse, key=score)
        for f in (best * 0.94, best * 1.06):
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

    frames, rots, centers, scores = track_projective(events, f_best, progress=True)
    wx, wy, valid = map_projective(events, frames, rots, f_best)
    index = (wy[valid] * WORLD_W + wx[valid]).astype(np.int64)
    on, off = accumulate(index, events["pol"][valid], WORLD_W * WORLD_H)
    on, off = on.reshape(WORLD_H, WORLD_W), off.reshape(WORLD_H, WORLD_W)
    r0, r1, c0, c1 = bbox(on + off)
    render(on[r0:r1, c0:c1], off[r0:r1, c0:c1]).save(out / f"{name}_worldmap.png")

    ypr = Rotation.from_matrix(rots).as_euler("yxz", degrees=True)
    with (out / f"{name}_pose.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["gframe", "yaw_deg", "pitch_deg", "roll_deg"])
        for gf, (yaw, pitch, roll) in zip(frames, ypr):
            writer.writerow([int(gf), f"{yaw:.5f}", f"{pitch:.5f}", f"{roll:.5f}"])
    summary = {
        "stream": args.stream.name,
        "focal_px": round(f_best, 1),
        "horizontal_fov_deg": round(float(np.degrees(2 * np.arctan(480.0 / f_best))), 2),
        "focal_search": search,
        "frame_rate_hz": round(float(rate), 2),
        "events": int(len(valid)),
        "mapped": int(valid.sum()),
        "yaw_deg_range": [round(float(ypr[:, 0].min()), 3), round(float(ypr[:, 0].max()), 3)],
        "pitch_deg_range": [round(float(ypr[:, 1].min()), 3), round(float(ypr[:, 1].max()), 3)],
        "roll_deg_range": [round(float(ypr[:, 2].min()), 3), round(float(ypr[:, 2].max()), 3)],
        "window_to_map_corr_median": round(float(np.nanmedian(scores)), 4),
    }
    (out / f"{name}_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
