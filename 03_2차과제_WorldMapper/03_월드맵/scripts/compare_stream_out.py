#!/usr/bin/env python3
"""Prepare inputs for the streaming testbenches and check their output.

  sim/tb_world_mapper_stream.sv               draft RTL (--design draft)
  ../04_RTL보완/tb/tb_world_mapper_stream_fs.sv frame-sync revision (--design frame_sync,
                                               needs --cfg and the bench's +APPLIED log)

  prepare: write the raw big-endian .dvs and the cfg table as 64-bit hex rows
           {cos_q14, sin_q14, world_cx, world_cy}, and print the plusargs
  compare: compare the bench's output hex with the bit-exact Python model
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np

from delta_stream import decode, load_words
from mapper_model import map_events, pack, read_applied, read_cfg


def prepare(args) -> None:
    args.workdir.mkdir(parents=True, exist_ok=True)
    words = load_words(args.stream)
    raw = args.workdir / f"{args.stream.stem}.dvs"
    words.astype(">u4").tofile(raw)
    plus = [f"+WORDS={raw}", f"+OUT={args.workdir / (args.stream.stem + '.out.hex')}"]
    if args.cfg:
        table = read_cfg(args.cfg)
        rows = [((int(c) & 0xFFFF) << 48) | ((int(s) & 0xFFFF) << 32) |
                ((int(x) & 0xFFFF) << 16) | (int(y) & 0xFFFF)
                for c, s, x, y in zip(table["cos_q14"], table["sin_q14"],
                                      table["world_cx"], table["world_cy"])]
        hexfile = args.workdir / f"{args.cfg.stem}.hex"
        hexfile.write_text("".join(f"{r:016x}\n" for r in rows), encoding="ascii")
        plus += [f"+CFG={hexfile}", f"+CFG_FIRST={int(table['gframe'][0])}",
                 f"+CFG_ROWS={len(rows)}"]
    print(" ".join(plus))


def compare(args) -> None:
    got = np.array([int(t, 16) for t in Path(args.out).read_text().split()], dtype=np.uint32)
    events = decode(load_words(args.stream))
    table = read_cfg(args.cfg) if args.cfg else None
    if args.design == "frame_sync":
        if table is None or args.applied is None:
            raise SystemExit("--design frame_sync needs --cfg and --applied")
        wx, wy, valid = map_events(events, table, orphan_reset=True,
                                   applied=read_applied(args.applied))
    else:
        wx, wy, valid = map_events(events, table)
    ref = pack(events["frame8"][valid], events["pol"][valid], wx[valid], wy[valid])
    same = len(got) == len(ref) and bool(np.array_equal(got, ref))
    print(f"STREAM_COMPARE bench_outputs={len(got)} model_outputs={len(ref)} bit_exact={same}")
    if not same:
        raise SystemExit(1)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("prepare")
    p.add_argument("stream", type=Path)
    p.add_argument("--cfg", type=Path)
    p.add_argument("--workdir", type=Path, default=Path("stream_tb"))
    c = sub.add_parser("compare")
    c.add_argument("stream", type=Path)
    c.add_argument("out", type=Path)
    c.add_argument("--cfg", type=Path)
    c.add_argument("--design", choices=["draft", "frame_sync"], default="draft")
    c.add_argument("--applied", type=Path, help="frame_sync: the bench's +APPLIED csv")
    args = parser.parse_args()
    prepare(args) if args.cmd == "prepare" else compare(args)


if __name__ == "__main__":
    main()
