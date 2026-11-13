#!/usr/bin/env python3
"""Estimate the per-frame sensor orientation from the events themselves.

The DELTA recordings carry no IMU data, so the orientation that the mapper
expects on its cfg ports is recovered offline as a stand-in for an IMU or
gimbal encoder.  The pose uses the RTL model directly:
    world = (X0, Y0) + R(theta) * (p - (480, 360))
Each window of frames is aligned to the map built from the previous windows
(frame-to-map tracking, which limits drift) with OpenCV's ECC maximization
under a Euclidean motion model.
"""

from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np

from mapper_model import SENSOR_CX, SENSOR_CY, WORLD_H, WORLD_W

SENSOR_W, SENSOR_H = 960, 720


def pose_matrix(theta: float, x0: float, y0: float) -> np.ndarray:
    """3x3 sensor-to-world transform for the RTL pose parameters."""
    c, s = np.cos(theta), np.sin(theta)
    return np.array([[c, -s, x0 - c * SENSOR_CX + s * SENSOR_CY],
                     [s, c, y0 - s * SENSOR_CX - c * SENSOR_CY],
                     [0.0, 0.0, 1.0]])


def matrix_pose(a: np.ndarray) -> tuple[float, float, float]:
    theta = float(np.arctan2(a[1, 0], a[0, 0]))
    center = a @ np.array([SENSOR_CX, SENSOR_CY, 1.0])
    return theta, float(center[0]), float(center[1])


@dataclass
class TrackResult:
    window_frames: np.ndarray   # center frame of each window (global frame index)
    window_pose: np.ndarray     # (n, 3) theta, X0, Y0 shifted into the world
    ecc_score: np.ndarray       # window-to-map correlation after alignment
    raw_score: np.ndarray       # window-to-map correlation with no compensation
    frames: np.ndarray          # every global frame covered by the stream
    pose: np.ndarray            # (m, 3) per-frame pose shifted into the world


def _ncc(a: np.ndarray, b: np.ndarray, mask: np.ndarray) -> float:
    m = mask.astype(bool)
    if m.sum() < 100:
        return np.nan
    a, b = a[m] - a[m].mean(), b[m] - b[m].mean()
    denom = np.sqrt((a * a).sum() * (b * b).sum())
    return float((a * b).sum() / denom) if denom > 0 else np.nan


def _event_image(x, y, shape=(SENSOR_H, SENSOR_W)) -> np.ndarray:
    flat = np.bincount(y.astype(np.int64) * shape[1] + x, minlength=shape[0] * shape[1])
    return flat[: shape[0] * shape[1]].reshape(shape).astype(np.float32)


def window_edges(g: np.ndarray, first: int, last: int, min_frames: int,
                 max_frames: int, target_events: int | None) -> np.ndarray:
    """Group frames until a window holds enough events (DVS output drops when
    the motion slows, so fixed windows starve exactly where drift starts).
    The default target is min_frames times the recording's median frame
    activity, so windows only stretch where the activity falls."""
    per_frame = np.bincount(g - first, minlength=last - first + 1)
    if target_events is None:
        target_events = int(min_frames * np.median(per_frame))
    edges = [first]
    count = length = 0
    for f, n in enumerate(per_frame):
        count += n
        length += 1
        if length >= max_frames or (length >= min_frames and count >= target_events):
            edges.append(first + f + 1)
            count = length = 0
    if edges[-1] != last + 1:
        edges.append(last + 1)
    return np.array(edges)


def track(events: dict, window: int = 4, max_window: int = 16, target_events: int | None = None,
          sigma: float = 2.0, canvas_scale: int = 2, levels: int = 2, iterations: int = 60,
          min_events: int = 2000, progress: bool = True) -> TrackResult:
    """Frame-to-map tracking of a decoded DELTA stream (see delta_stream.decode)."""
    valid = (events["x"] < SENSOR_W) & (events["y"] < SENSOR_H)
    x = events["x"][valid].astype(np.int64)
    y = events["y"][valid].astype(np.int64)
    g = events["gframe"][valid].astype(np.int64)
    order = np.argsort(g, kind="stable")
    x, y, g = x[order], y[order], g[order]
    first, last = int(g[0]), int(g[-1])
    edges = window_edges(g, first, last, window, max_window, target_events)
    bounds = np.searchsorted(g, edges)

    # The tracking canvas is larger than the world so a long pan never clips;
    # the trajectory is re-centred into the 4096 x 2048 world afterwards.
    canvas_w, canvas_h = WORLD_W * canvas_scale, WORLD_H * canvas_scale
    origin = np.array([canvas_w / 2, canvas_h / 2])
    canvas = np.zeros((canvas_h, canvas_w), dtype=np.float32)
    raw_acc = np.zeros((SENSOR_H, SENSOR_W), dtype=np.float32)
    criteria = (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, iterations, 1e-6)
    ksize = int(6 * sigma) | 1

    poses, scores, raw_scores, centers = [], [], [], []
    a_prev = a_prev2 = None
    for k in range(len(edges) - 1):
        lo, hi = bounds[k], bounds[k + 1]
        if hi <= lo:
            continue
        counts = _event_image(x[lo:hi], y[lo:hi])
        img = cv2.GaussianBlur(counts, (ksize, ksize), sigma)
        # Baseline: the same window against an uncompensated sensor-frame map.
        raw_ref = cv2.GaussianBlur(raw_acc, (ksize, ksize), sigma)
        raw_scores.append(_ncc(img, raw_ref, raw_ref > 0) if k else np.nan)
        raw_acc += counts
        if a_prev is None:
            a_k = pose_matrix(0.0, *origin)
            score = np.nan
        else:
            # Constant-velocity prediction, then ECC refinement against the map.
            a_pred = a_prev @ np.linalg.inv(a_prev2) @ a_prev if a_prev2 is not None else a_prev
            ref = cv2.warpAffine(canvas, a_pred[:2], (SENSOR_W, SENSOR_H),
                                 flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)
            ref = cv2.GaussianBlur(ref, (ksize, ksize), sigma)
            mask = (ref > 1e-3 * max(float(ref.max()), 1e-6)).astype(np.uint8)
            warp = np.eye(2, 3, dtype=np.float32)
            score = np.nan
            if hi - lo >= min_events and mask.mean() > 0.05:
                try:
                    for level in reversed(range(levels)):
                        f = 0.5 ** level
                        tpl = cv2.resize(img, None, fx=f, fy=f, interpolation=cv2.INTER_AREA)
                        inp = cv2.resize(ref, None, fx=f, fy=f, interpolation=cv2.INTER_AREA)
                        msk = cv2.resize(mask, None, fx=f, fy=f, interpolation=cv2.INTER_NEAREST)
                        w = warp.copy()
                        w[:, 2] *= f
                        score, w = cv2.findTransformECC(tpl, inp, w, cv2.MOTION_EUCLIDEAN,
                                                        criteria, msk, 1)
                        warp = w.copy()
                        warp[:, 2] /= f
                except cv2.error:
                    warp = np.eye(2, 3, dtype=np.float32)
                    score = np.nan
            a_k = a_pred @ np.vstack([warp.astype(np.float64), [0.0, 0.0, 1.0]])
        # Splat this window's events into the canvas with the estimated pose.
        wx = a_k[0, 0] * x[lo:hi] + a_k[0, 1] * y[lo:hi] + a_k[0, 2]
        wy = a_k[1, 0] * x[lo:hi] + a_k[1, 1] * y[lo:hi] + a_k[1, 2]
        ix, iy = np.rint(wx).astype(np.int64), np.rint(wy).astype(np.int64)
        inside = (ix >= 0) & (ix < canvas_w) & (iy >= 0) & (iy < canvas_h)
        np.add.at(canvas.reshape(-1), iy[inside] * canvas_w + ix[inside], 1.0)
        poses.append(matrix_pose(a_k))
        scores.append(score)
        centers.append((edges[k] + edges[k + 1] - 1) / 2)
        a_prev2, a_prev = a_prev, a_k
        if progress and k % 50 == 0:
            th, px, py = poses[-1]
            print(f"  window {k:4d}/{len(edges) - 1} frame {edges[k]:5d} "
                  f"theta={np.degrees(th):8.3f} X0={px - origin[0]:8.1f} "
                  f"Y0={py - origin[1]:8.1f} ecc={score:.3f}", flush=True)

    poses = np.array(poses)
    poses[:, 0] = np.unwrap(poses[:, 0])
    centers = np.array(centers)
    frames = np.arange(first, last + 1)
    per_frame = np.stack([np.interp(frames, centers, poses[:, i]) for i in range(3)], axis=1)
    # Re-centre: put the middle of the swept sensor footprint at the world centre.
    corners = np.array([[0, 0], [SENSOR_W - 1, 0], [0, SENSOR_H - 1],
                        [SENSOR_W - 1, SENSOR_H - 1]], dtype=np.float64)
    pts = []
    for th, px, py in per_frame[:: max(1, len(per_frame) // 200)]:
        a = pose_matrix(th, px, py)
        pts.append((a[:2, :2] @ corners.T).T + a[:2, 2])
    pts = np.concatenate(pts)
    shift = np.array([WORLD_W / 2, WORLD_H / 2]) - (pts.min(0) + pts.max(0)) / 2
    per_frame[:, 1:] += shift
    poses[:, 1:] += shift
    return TrackResult(centers, poses, np.array(scores), np.array(raw_scores), frames, per_frame)
