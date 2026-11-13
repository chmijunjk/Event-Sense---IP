#!/usr/bin/env python3
"""Run the world mapper RTL on a DELTA stream with Verilator and compare it to the model.

--design draft      the team draft (01_팀원초안/rtl): the harness drives the
                    cfg ports per frame
--design frame_sync the 2026-10-14 revision (04_RTL보완/rtl): the harness acts
                    as the host and writes each frame's orientation through the
                    frame-synchronous update port, optionally late or dropped;
                    the model then uses the orientation the block applied

The harness streams packets back-to-back and records every memory request;
the Python model (delta_stream + mapper_model) must reproduce it bit for bit.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
import time
from pathlib import Path

import numpy as np

from delta_stream import decode, load_words
from mapper_model import map_events, pack, read_applied, read_cfg

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
DESIGNS = {
    "draft": {
        "rtl_dir": ROOT.parent / "01_팀원초안" / "rtl",
        "rtl_files": ["delta_packet_decoder.sv", "world_coord_mapper_3mul.sv",
                      "dvs_world_mapper_top.sv"],
        "harness": ROOT / "sim" / "world_mapper_harness.cpp",
        "exe": "world_mapper_harness",
    },
    "frame_sync": {
        "rtl_dir": ROOT.parent / "04_RTL보완" / "rtl",
        "rtl_files": ["delta_packet_decoder.sv", "orientation_frame_sync.sv",
                      "world_coord_mapper_3mul.sv", "dvs_world_mapper_top.sv"],
        "harness": ROOT.parent / "04_RTL보완" / "sim" / "world_mapper_fs_harness.cpp",
        "exe": "world_mapper_fs_harness",
    },
    # Same ports and harness; the mapper reads the orientation live and the
    # decoder holds a new frame until the mapper stages drain.
    "frame_sync_area": {
        "rtl_dir": ROOT.parent / "04_RTL보완" / "rtl_area",
        "rtl_files": ["delta_packet_decoder.sv", "orientation_frame_sync.sv",
                      "world_coord_mapper_3mul.sv", "dvs_world_mapper_top.sv"],
        "harness": ROOT.parent / "04_RTL보완" / "sim" / "world_mapper_fs_harness.cpp",
        "exe": "world_mapper_fs_harness",
    },
}


def build(design: str, build_dir: Path, rtl_dir: Path | None) -> Path:
    spec = DESIGNS[design]
    rtl_dir = rtl_dir or spec["rtl_dir"]
    exe = build_dir / spec["exe"]
    sources = [rtl_dir / f for f in spec["rtl_files"]] + [spec["harness"]]
    if exe.exists() and all(exe.stat().st_mtime > s.stat().st_mtime for s in sources):
        return exe
    if shutil.which("verilator") is None:
        raise SystemExit("verilator not found (apt-get install verilator)")
    build_dir.mkdir(parents=True, exist_ok=True)
    cmd = ["verilator", "--cc", "--exe", "--build", "-O3", "-j", "4", "-Wno-fatal",
           "--top-module", "dvs_world_mapper_top", "-Mdir", str(build_dir),
           "-o", exe.name, *map(str, sources)]
    log = build_dir / "verilator_build.log"
    with log.open("w") as handle:
        result = subprocess.run(cmd, stdout=handle, stderr=subprocess.STDOUT)
    if result.returncode != 0:
        raise SystemExit(f"verilator build failed, see {log}")
    return exe


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path, help=".dvs, .zip with one .dvs, or .hex")
    parser.add_argument("--design", choices=sorted(DESIGNS), default="draft")
    parser.add_argument("--cfg", type=Path, help="per-frame cfg CSV (default: fixed 0 deg)")
    parser.add_argument("--stall", type=float, default=0.0, help="mem_ready=0 probability")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--host-delay", type=int, default=0,
                        help="frame_sync: cycles between frame_start and the host write")
    parser.add_argument("--drop-every", type=int, default=0,
                        help="frame_sync: the host skips the orientation of every k-th frame")
    parser.add_argument("--workdir", type=Path, default=ROOT / "work")
    parser.add_argument("--build-dir", type=Path, help="default: build/<design>")
    parser.add_argument("--rtl-dir", type=Path, help="override the design's RTL directory")
    parser.add_argument("--keep-map", action="store_true",
                        help="draft: keep the RTL world map counts")
    args = parser.parse_args()

    exe = build(args.design, args.build_dir or ROOT / "build" / args.design, args.rtl_dir)
    words = load_words(args.stream)
    args.workdir.mkdir(parents=True, exist_ok=True)
    tag = f"{args.stream.stem}_{args.design}" + (f"_{args.cfg.stem}" if args.cfg else "_0deg")
    raw = args.workdir / f"{tag}.words.dvs"
    words.astype(">u4").tofile(raw)
    out = args.workdir / f"{tag}.rtl_out.u32"
    world = args.workdir / f"{tag}.rtl_map.u32"
    applied_path = args.workdir / f"{tag}.applied.csv"
    cfg_path = args.cfg
    if args.design.startswith("frame_sync") and cfg_path is None:
        # The host needs a table; one 0-degree row is clamped to every frame.
        cfg_path = args.workdir / f"{tag}.cfg0.csv"
        cfg_path.write_text("gframe,cos_q14,sin_q14,world_cx,world_cy,theta_deg\n"
                            "0,16384,0,2048,1024,0.0\n", encoding="ascii")

    cmd = [str(exe), "--words", str(raw), "--out", str(out), "--stall", str(args.stall),
           "--seed", str(args.seed)]
    if cfg_path:
        cmd += ["--cfg", str(cfg_path)]
    if args.design.startswith("frame_sync"):
        cmd += ["--applied", str(applied_path), "--host-delay", str(args.host_delay),
                "--drop-every", str(args.drop_every)]
    elif args.keep_map:
        cmd += ["--map", str(world)]
    start = time.time()
    result = subprocess.run(cmd, capture_output=True, text=True)
    elapsed = time.time() - start
    sys.stdout.write(result.stdout)
    if result.returncode != 0:
        sys.stderr.write(result.stderr)
        raise SystemExit(f"harness failed with code {result.returncode}")

    events = decode(words)
    table = read_cfg(cfg_path) if cfg_path else None
    if args.design.startswith("frame_sync"):
        wx, wy, valid = map_events(events, table, orphan_reset=True,
                                   applied=read_applied(applied_path))
    else:
        wx, wy, valid = map_events(events, table)
    ref = pack(events["frame8"][valid], events["pol"][valid], wx[valid], wy[valid])
    rtl = np.fromfile(out, dtype="<u4")
    same = len(rtl) == len(ref) and bool(np.array_equal(rtl, ref))
    print(f"MODEL_COMPARE design={args.design} rtl_outputs={len(rtl)} model_outputs={len(ref)} "
          f"bit_exact={same} sim_seconds={elapsed:.1f}")
    if not same:
        n = min(len(rtl), len(ref))
        diff = np.flatnonzero(rtl[:n] != ref[:n])
        first = int(diff[0]) if len(diff) else n
        print(f"first mismatch at output {first}: "
              f"rtl={rtl[first] if first < len(rtl) else None} "
              f"model={ref[first] if first < len(ref) else None}")
        raise SystemExit(1)
    out.unlink()
    raw.unlink()


if __name__ == "__main__":
    main()
