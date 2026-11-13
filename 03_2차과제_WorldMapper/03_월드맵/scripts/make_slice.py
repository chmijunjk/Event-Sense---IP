#!/usr/bin/env python3
"""Cut a few whole frames out of an official recording for gate-level sim.

The slice starts at the first COLUMN of global frame --start and ends just
before the first COLUMN of frame --start + --frames, so it carries no group
words without a column context.  Written to --out-dir:

  <name>.dvs           raw big-endian DELTA words for tb_world_mapper_stream_fs.sv
  <name>_cfg.csv/.hex  orientation table renumbered to the slice's own frames
  <name>_expected.hex.gz  bit-exact model output for an on-time host (every
                       frame uses its own orientation; any +STALL gives the
                       same file)
  <name>_meta.txt      counts, plusargs and the md5 of the expected output
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
from pathlib import Path

import numpy as np

from delta_stream import classify, column_context, decode, load_words
from mapper_model import CFG_FIELDS, map_events, pack, read_cfg


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    parser.add_argument("--cfg", type=Path, required=True)
    parser.add_argument("--start", type=int, required=True, help="first global frame")
    parser.add_argument("--frames", type=int, default=12)
    parser.add_argument("--name", default="slice")
    parser.add_argument("--out-dir", type=Path, default=Path("."))
    args = parser.parse_args()

    words = load_words(args.stream)
    kinds = classify(words)
    ctx = column_context(words, kinds)
    cols = np.flatnonzero(kinds["column"])
    col_g = ctx["gframe"][cols]
    begin = cols[np.searchsorted(col_g, args.start)]
    stop_at = np.searchsorted(col_g, args.start + args.frames)
    end = cols[stop_at] if stop_at < len(cols) else len(words)
    if ctx["gframe"][begin] != args.start:
        raise SystemExit(f"frame {args.start} has no COLUMN")
    part = words[begin:end]

    # The slice decoder numbers frames from the first COLUMN's 8-bit frame.
    events = decode(part)
    first = int(events["stats"]["first_gframe"])
    last = int(events["stats"]["last_gframe"])
    shift = args.start - first
    table = read_cfg(args.cfg)
    index = np.arange(first, last + 1) + shift - table["gframe"][0]
    if index.min() < 0 or index.max() >= len(table["gframe"]):
        raise SystemExit("cfg table does not cover the slice")
    args.out_dir.mkdir(parents=True, exist_ok=True)
    stem = args.out_dir / args.name
    sliced = {key: table[key][index] for key in ("cos_q14", "sin_q14", "world_cx", "world_cy",
                                                 "theta_deg")}
    sliced["gframe"] = np.arange(first, last + 1)
    with stem.with_name(f"{args.name}_cfg.csv").open("w", encoding="ascii") as handle:
        handle.write(",".join(CFG_FIELDS) + "\n")
        for i, g in enumerate(sliced["gframe"]):
            handle.write(f"{g},{sliced['cos_q14'][i]},{sliced['sin_q14'][i]},"
                         f"{sliced['world_cx'][i]},{sliced['world_cy'][i]},"
                         f"{sliced['theta_deg'][i]:.6f}\n")
    rows = [((int(c) & 0xFFFF) << 48) | ((int(s) & 0xFFFF) << 32) | ((int(x) & 0xFFFF) << 16) |
            (int(y) & 0xFFFF) for c, s, x, y in zip(sliced["cos_q14"], sliced["sin_q14"],
                                                    sliced["world_cx"], sliced["world_cy"])]
    stem.with_name(f"{args.name}_cfg.hex").write_text("".join(f"{r:016x}\n" for r in rows),
                                                      encoding="ascii")
    part.astype(">u4").tofile(stem.with_suffix(".dvs"))

    applied = {g: g for g in range(first, last + 1)}
    wx, wy, valid = map_events(events, sliced, orphan_reset=True, applied=applied)
    ref = pack(events["frame8"][valid], events["pol"][valid], wx[valid], wy[valid])
    text = "".join(f"{int(v):08x}\n" for v in ref).encode("ascii")
    with gzip.GzipFile(stem.with_name(f"{args.name}_expected.hex.gz"), "wb", mtime=0) as handle:
        handle.write(text)
    md5 = hashlib.md5(text).hexdigest()
    stats = events["stats"]
    meta = [
        f"source={args.stream.name}",
        f"global_frames={args.start}..{args.start + args.frames - 1}",
        f"slice_frames={first}..{last}",
        f"theta_deg={sliced['theta_deg'][0]:.3f}..{sliced['theta_deg'][-1]:.3f}",
        f"words={len(part)} events={stats['events']} outputs={len(ref)}",
        f"expected_md5={md5}",
        f"plusargs=+WORDS={args.name}.dvs +CFG={args.name}_cfg.hex +CFG_FIRST={first} "
        f"+CFG_ROWS={len(rows)}",
    ]
    stem.with_name(f"{args.name}_meta.txt").write_text("\n".join(meta) + "\n", encoding="ascii")
    print("\n".join(meta))


if __name__ == "__main__":
    main()
