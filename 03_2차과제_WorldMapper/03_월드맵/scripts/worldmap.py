#!/usr/bin/env python3
"""Build a world map from a DELTA recording with the bit-exact RTL model.

1. decode the packet stream in RTL order (delta_stream)
2. estimate the per-frame orientation from the events (tracker), or load a
   cfg table, and quantize it to the RTL registers (cos/sin Q1.14, world X0/Y0)
3. map every event with the bit-exact mapper model and accumulate ON/OFF
   counts in the 4096 x 2048 world memory
4. save the world map, the uncompensated sensor-frame accumulation, the pose
   plot, the cfg CSV for the RTL harness, and a JSON summary
"""

from __future__ import annotations

import argparse
import json
import time
from pathlib import Path

import numpy as np
from PIL import Image

from delta_stream import decode, frame_times, load_words
from mapper_model import WORLD_H, WORLD_W, map_events, read_cfg, write_cfg

SENSOR_W, SENSOR_H = 960, 720


def render(on: np.ndarray, off: np.ndarray, clip_pct: float = 99.5) -> Image.Image:
    """White background, ON events red, OFF events blue, log-scaled density."""
    total = on.astype(np.float64) + off
    support = total[total > 0]
    top = np.percentile(np.log1p(support), clip_pct) if support.size else 1.0
    alpha = np.clip(np.log1p(total) / max(top, 1e-9), 0.0, 1.0)[..., None]
    frac_on = np.divide(on, total, out=np.zeros_like(total), where=total > 0)[..., None]
    red = np.array([0.86, 0.12, 0.16])
    blue = np.array([0.20, 0.25, 0.85])
    color = frac_on * red + (1 - frac_on) * blue
    rgb = (1 - alpha) * 1.0 + alpha * color
    return Image.fromarray((rgb * 255).astype(np.uint8))


def accumulate(index: np.ndarray, pol: np.ndarray, size: int):
    on = np.bincount(index[pol == 1], minlength=size)[:size]
    off = np.bincount(index[pol == 0], minlength=size)[:size]
    return on, off


def bbox(total: np.ndarray, margin: int = 32):
    rows = np.flatnonzero(total.any(axis=1))
    cols = np.flatnonzero(total.any(axis=0))
    if not len(rows):
        return 0, total.shape[0], 0, total.shape[1]
    return (max(rows[0] - margin, 0), min(rows[-1] + margin + 1, total.shape[0]),
            max(cols[0] - margin, 0), min(cols[-1] + margin + 1, total.shape[1]))


def plot_pose(path: Path, seconds: np.ndarray, table: dict, scores: dict) -> None:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, axes = plt.subplots(3, 1, figsize=(8, 7), sharex=True)
    axes[0].plot(seconds, table["theta_deg"], color="#c0392b")
    axes[0].set_ylabel("theta [deg]")
    axes[1].plot(seconds, table["world_cx"], label="X0", color="#2c3e50")
    axes[1].plot(seconds, table["world_cy"], label="Y0", color="#7f8c8d")
    axes[1].set_ylabel("world centre [px]")
    axes[1].legend(loc="best")
    if scores:
        axes[2].plot(scores["t"], scores["raw"], ".", ms=2, color="#95a5a6",
                     label="no compensation")
        axes[2].plot(scores["t"], scores["ecc"], ".", ms=2, color="#27ae60",
                     label="orientation compensated")
        axes[2].legend(loc="best")
    axes[2].set_ylabel("window-to-map corr.")
    axes[2].set_xlabel("time [s]")
    for ax in axes:
        ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(path, dpi=120)
    plt.close(fig)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    parser.add_argument("--name", help="output prefix (default: stream stem)")
    parser.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parents[1] / "results")
    parser.add_argument("--cfg", type=Path, help="use this cfg table instead of tracking")
    parser.add_argument("--window", type=int, default=4, help="frames per tracking window")
    parser.add_argument("--max-window", type=int, default=16,
                        help="longest window when activity drops (= --window for fixed)")
    parser.add_argument("--max-frames", type=int, help="only use the first N frames")
    args = parser.parse_args()

    name = args.name or args.stream.stem
    out = args.out_dir / name
    out.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    words = load_words(args.stream)
    events = decode(words)
    stats = events["stats"]
    if args.max_frames:
        keep = events["gframe"] < stats["first_gframe"] + args.max_frames
        events = {k: (v[keep] if isinstance(v, np.ndarray) else v) for k, v in events.items()}
    print(f"[{name}] decoded {len(events['x']):,} events in {time.time() - t0:.1f}s")

    times = frame_times(words)
    frame_rate = (len(times) - 1) / (times[-1] - times[0]) if len(times) > 1 else 1293.0
    scores = {}
    if args.cfg:
        table = read_cfg(args.cfg)
        cfg_path = args.cfg
    else:
        from tracker import track

        t1 = time.time()
        result = track(events, window=args.window, max_window=max(args.window, args.max_window))
        print(f"[{name}] tracked {len(result.window_frames)} windows in {time.time() - t1:.1f}s")
        cfg_path = out / f"{name}_cfg.csv"
        table = write_cfg(cfg_path, result.frames, result.pose[:, 0],
                          result.pose[:, 1], result.pose[:, 2])
        base = result.frames[0]
        scores = {"t": (result.window_frames - base) / frame_rate,
                  "ecc": result.ecc_score, "raw": result.raw_score}

    wx, wy, valid = map_events(events, table)
    index = wy[valid].astype(np.int64) * WORLD_W + wx[valid]
    on, off = accumulate(index, events["pol"][valid], WORLD_W * WORLD_H)
    on, off = on.reshape(WORLD_H, WORLD_W), off.reshape(WORLD_H, WORLD_W)
    r0, r1, c0, c1 = bbox(on + off)
    render(on[r0:r1, c0:c1], off[r0:r1, c0:c1]).save(out / f"{name}_worldmap.png")
    full = render(on, off).resize((WORLD_W // 4, WORLD_H // 4), Image.LANCZOS)
    full.save(out / f"{name}_worldmap_full_quarter.png")

    sensor_ok = (events["x"] < SENSOR_W) & (events["y"] < SENSOR_H)
    sidx = (events["y"][sensor_ok].astype(np.int64) * SENSOR_W + events["x"][sensor_ok])
    son, soff = accumulate(sidx, events["pol"][sensor_ok], SENSOR_W * SENSOR_H)
    render(son.reshape(SENSOR_H, SENSOR_W), soff.reshape(SENSOR_H, SENSOR_W)).save(
        out / f"{name}_sensor_raw.png")

    seconds = (table["gframe"] - table["gframe"][0]) / frame_rate
    plot_pose(out / f"{name}_pose.png", seconds, table, scores)

    summary = {
        "stream": args.stream.name,
        "events": int(len(events["x"])),
        "mapped": int(valid.sum()),
        "dropped_out_of_world": int((~valid).sum()),
        "frames": int(len(table["gframe"])),
        "frame_rate_hz": round(float(frame_rate), 2),
        "theta_deg_range": [round(float(table["theta_deg"].min()), 3),
                            round(float(table["theta_deg"].max()), 3)],
        "world_cx_range": [int(table["world_cx"].min()), int(table["world_cx"].max())],
        "world_cy_range": [int(table["world_cy"].min()), int(table["world_cy"].max())],
        "world_bbox_rows_cols": [int(r0), int(r1), int(c0), int(c1)],
        "cfg_csv": cfg_path.name,
        "stream_stats": stats,
    }
    if scores:
        summary["window_to_map_corr_median"] = {
            "orientation_compensated": round(float(np.nanmedian(scores["ecc"])), 4),
            "no_compensation": round(float(np.nanmedian(scores["raw"])), 4),
        }
    (out / f"{name}_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in summary.items() if k != "stream_stats"}, indent=2))


if __name__ == "__main__":
    main()
