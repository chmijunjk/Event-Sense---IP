#!/usr/bin/env python3
"""Compare a tracked cfg table with the synthetic ground truth.

The tracker's world frame is arbitrary (it starts at its first window), so
the ground truth is first mapped into it with the single rigid transform that
best fits all sensor-corner positions (2D Kabsch).  The remaining error is
what would blur the world map: rotation difference and the largest
displacement of the four sensor corners per frame.
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path

import numpy as np

from mapper_model import read_cfg
from tracker import SENSOR_H, SENSOR_W, pose_matrix

CORNERS = np.array([[0, 0, 1], [SENSOR_W - 1, 0, 1], [0, SENSOR_H - 1, 1],
                    [SENSOR_W - 1, SENSOR_H - 1, 1]], dtype=np.float64).T


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("cfg", type=Path)
    parser.add_argument("truth", type=Path)
    args = parser.parse_args()

    table = read_cfg(args.cfg)
    with args.truth.open() as handle:
        rows = list(csv.DictReader(handle))
    gt = {int(r["gframe"]): (np.radians(float(r["theta_deg"])), float(r["x0"]), float(r["y0"]))
          for r in rows}
    frames = [int(g) for g in table["gframe"] if int(g) in gt]
    est = {int(g): (np.radians(t), float(x), float(y)) for g, t, x, y in
           zip(table["gframe"], table["theta_deg"], table["world_cx"], table["world_cy"])}

    p = np.concatenate([(pose_matrix(*est[g]) @ CORNERS)[:2].T for g in frames])
    q = np.concatenate([(pose_matrix(*gt[g]) @ CORNERS)[:2].T for g in frames])
    pm, qm = p.mean(0), q.mean(0)
    u, _, vt = np.linalg.svd((q - qm).T @ (p - pm))
    rot = (u @ vt).T
    if np.linalg.det(rot) < 0:
        vt[-1] *= -1
        rot = (u @ vt).T
    align = np.eye(3)
    align[:2, :2] = rot
    align[:2, 2] = pm - rot @ qm
    rot_err, corner_err = [], []
    for g in frames:
        a_est = pose_matrix(*est[g])
        a_gt = align @ pose_matrix(*gt[g])
        rot_err.append(np.degrees(np.arctan2(a_est[1, 0], a_est[0, 0]) -
                                  np.arctan2(a_gt[1, 0], a_gt[0, 0])))
        corner_err.append(np.max(np.linalg.norm((a_est @ CORNERS - a_gt @ CORNERS)[:2], axis=0)))
    rot_err, corner_err = np.abs(np.array(rot_err)), np.array(corner_err)
    report = {
        "frames": len(frames),
        "truth_theta_deg_span": round(float(np.degrees(gt[frames[-1]][0] - gt[frames[0]][0])), 3),
        "rotation_error_deg": {"max": round(float(rot_err.max()), 4),
                               "rms": round(float(np.sqrt((rot_err ** 2).mean())), 4)},
        "corner_error_px": {"max": round(float(corner_err.max()), 3),
                            "rms": round(float(np.sqrt((corner_err ** 2).mean())), 3),
                            "final": round(float(corner_err[-1]), 3)},
        "note": "cfg world_cx/world_cy are integer registers, so up to ~0.7 px is quantization",
    }
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
