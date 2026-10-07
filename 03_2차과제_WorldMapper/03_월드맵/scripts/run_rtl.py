#!/usr/bin/env python3
"""Run the draft RTL on a DELTA stream with Verilator and compare it to the model.

The harness streams packets back-to-back, applies the per-frame cfg table,
and records every memory request.  The Python model (delta_stream +
mapper_model) must reproduce the RTL output stream bit for bit.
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
from mapper_model import map_events, pack, read_cfg

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
RTL_DIR = ROOT.parent / "01_팀원초안" / "rtl"
RTL_FILES = ["delta_packet_decoder.sv", "world_coord_mapper_3mul.sv", "dvs_world_mapper_top.sv"]


def build(build_dir: Path, rtl_dir: Path) -> Path:
    exe = build_dir / "world_mapper_harness"
    sources = [rtl_dir / f for f in RTL_FILES] + [ROOT / "sim" / "world_mapper_harness.cpp"]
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


def model_stream(words: np.ndarray, cfg_path: Path | None) -> np.ndarray:
    events = decode(words)
    wx, wy, valid = map_events(events, read_cfg(cfg_path) if cfg_path else None)
    return pack(events["frame8"][valid], events["pol"][valid], wx[valid], wy[valid])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path, help=".dvs, .zip with one .dvs, or .hex")
    parser.add_argument("--cfg", type=Path, help="per-frame cfg CSV (default: fixed 0 deg)")
    parser.add_argument("--stall", type=float, default=0.0, help="mem_ready=0 probability")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--workdir", type=Path, default=ROOT / "work")
    parser.add_argument("--build-dir", type=Path, default=ROOT / "build")
    parser.add_argument("--rtl-dir", type=Path, default=RTL_DIR)
    parser.add_argument("--keep-map", action="store_true", help="keep the RTL world map counts")
    args = parser.parse_args()

    exe = build(args.build_dir, args.rtl_dir)
    words = load_words(args.stream)
    args.workdir.mkdir(parents=True, exist_ok=True)
    tag = args.stream.stem + (f"_{args.cfg.stem}" if args.cfg else "_0deg")
    raw = args.workdir / f"{args.stream.stem}.words.dvs"
    words.astype(">u4").tofile(raw)
    out = args.workdir / f"{tag}.rtl_out.u32"
    world = args.workdir / f"{tag}.rtl_map.u32"

    cmd = [str(exe), "--words", str(raw), "--out", str(out), "--stall", str(args.stall),
           "--seed", str(args.seed)]
    if args.cfg:
        cmd += ["--cfg", str(args.cfg)]
    if args.keep_map:
        cmd += ["--map", str(world)]
    start = time.time()
    result = subprocess.run(cmd, capture_output=True, text=True)
    elapsed = time.time() - start
    sys.stdout.write(result.stdout)
    if result.returncode != 0:
        sys.stderr.write(result.stderr)
        raise SystemExit(f"harness failed with code {result.returncode}")

    rtl = np.fromfile(out, dtype="<u4")
    ref = model_stream(words, args.cfg)
    same = len(rtl) == len(ref) and bool(np.array_equal(rtl, ref))
    print(f"MODEL_COMPARE rtl_outputs={len(rtl)} model_outputs={len(ref)} "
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
