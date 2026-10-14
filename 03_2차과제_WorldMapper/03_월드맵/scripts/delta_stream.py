#!/usr/bin/env python3
"""DELTA DVS packet stream decoder that reproduces the RTL event order.

The field interpretation follows rtl/delta_packet_decoder.sv of the team draft:
  COLUMN    type[31:26]=1, mirror[23], frame[18:11], column[10:0]
  TIMESTAMP type[31:26]=2, FRAME_END type[31:26]=3
  GROUP     bit31=1, offset[30:26], group[24:18], polarity[17:16], masks[15:0]
  SGROUP (offset=0): mask[15:8] OFF first, then mask[7:0] ON
  MGROUP (offset>0): mask[7:0] at group (pol bit16), then mask[15:8] at
                     group +/- offset (pol bit17, minus when mirror=1)
Within a mask the lowest set bit is emitted first.  Group words that arrive
before the first COLUMN use the RTL reset context (column 0, frame 0).
"""

from __future__ import annotations

import argparse
import zipfile
from pathlib import Path

import numpy as np

TYPE_COLUMN, TYPE_TIMESTAMP, TYPE_FRAME_END = 1, 2, 3


def load_words(path: str | Path) -> np.ndarray:
    """Read a big-endian .dvs file, a zip holding one .dvs, or a .hex vector."""
    path = Path(path)
    suffix = path.suffix.lower()
    if suffix == ".hex":
        text = path.read_text(encoding="ascii").split()
        return np.array([int(token, 16) for token in text], dtype=np.uint32)
    if suffix == ".zip":
        with zipfile.ZipFile(path) as archive:
            names = [n for n in archive.namelist() if n.lower().endswith(".dvs")]
            if len(names) != 1:
                raise SystemExit(f"{path}: expected one .dvs member, found {names}")
            payload = archive.read(names[0])
    else:
        payload = path.read_bytes()
    count = len(payload) // 4
    return np.frombuffer(payload[: count * 4], dtype=">u4").astype(np.uint32)


def classify(words: np.ndarray) -> dict[str, np.ndarray]:
    is_group = (words >> 31) == 1
    ptype = (words >> 26) & 0x3F
    is_col = ~is_group & (ptype == TYPE_COLUMN)
    is_ts = ~is_group & (ptype == TYPE_TIMESTAMP)
    is_fe = ~is_group & (ptype == TYPE_FRAME_END)
    return {
        "group": is_group,
        "column": is_col,
        "timestamp": is_ts,
        "frame_end": is_fe,
        "unknown": ~(is_group | is_col | is_ts | is_fe),
    }


def column_context(words: np.ndarray, kinds: dict[str, np.ndarray]):
    """Per-word column, 8-bit frame, mirror, and unwrapped global frame."""
    index = np.arange(len(words), dtype=np.int64)
    last_col = np.maximum.accumulate(np.where(kinds["column"], index, -1))
    has_ctx = last_col >= 0
    ctx = np.where(has_ctx, words[np.maximum(last_col, 0)], 0).astype(np.uint32)

    col_words = words[kinds["column"]]
    col_frame8 = ((col_words >> 11) & 0xFF).astype(np.int64)
    if len(col_frame8):
        steps = np.diff(col_frame8, prepend=col_frame8[0]) % 256
        col_gframe = col_frame8[0] + np.cumsum(steps)
        first_gframe = int(col_frame8[0])
    else:
        col_gframe = np.zeros(0, dtype=np.int64)
        first_gframe = 0
    # Map each word to the global frame of its latest COLUMN.  Words before the
    # first COLUMN belong to the first frame for orientation purposes.
    col_rank = np.cumsum(kinds["column"]) - 1
    gframe = np.where(has_ctx, col_gframe[np.maximum(col_rank, 0)] if len(col_gframe) else 0,
                      first_gframe)
    return {
        "column": ctx & 0x7FF,
        "frame8": (ctx >> 11) & 0xFF,
        "mirror": (ctx >> 23) & 1,
        "gframe": gframe.astype(np.int64),
        "has_context": has_ctx,
        "first_gframe": first_gframe,
    }


def expand_groups(gw, column, frame8, mirror, gframe, ctx=None):
    """Expand group words into events in the RTL serialization order.

    ctx marks group words that follow a COLUMN; events without it come from
    group words before the first COLUMN (RTL reset context)."""
    offset = (gw >> 26) & 0x1F
    group = (gw >> 18) & 0x7F
    mask1 = gw & 0xFF
    mask2 = (gw >> 8) & 0xFF
    single = offset == 0
    first_mask = np.where(single, mask2, mask1)
    second_mask = np.where(single, mask1, mask2)
    first_pol = np.where(single, 0, (gw >> 16) & 1)
    second_pol = np.where(single, 1, (gw >> 17) & 1)
    second_group = np.where(
        single,
        group,
        np.where(mirror == 1, (group - offset) & 0x7F, (group + offset) & 0x7F),
    )
    bits = np.arange(8, dtype=np.uint32)
    hit = np.concatenate(
        [((first_mask[:, None] >> bits) & 1), ((second_mask[:, None] >> bits) & 1)], axis=1
    ).astype(bool)
    rows = np.concatenate(
        [group[:, None] * 8 + bits, second_group[:, None] * 8 + bits], axis=1
    ) & 0x3FF
    pols = np.concatenate(
        [np.broadcast_to(first_pol[:, None], (len(gw), 8)),
         np.broadcast_to(second_pol[:, None], (len(gw), 8))], axis=1
    )
    flat = hit.ravel()
    per_word = hit.sum(axis=1)
    if ctx is None:
        ctx = np.ones(len(gw), dtype=bool)
    return {
        "x": np.repeat((column & 0x3FF).astype(np.uint16), per_word),
        "y": rows.ravel()[flat].astype(np.uint16),
        "pol": pols.ravel()[flat].astype(np.uint8),
        "frame8": np.repeat(frame8.astype(np.uint8), per_word),
        "gframe": np.repeat(gframe.astype(np.int32), per_word),
        "ctx": np.repeat(np.asarray(ctx, dtype=bool), per_word),
    }


def decode(words: np.ndarray, chunk_words: int = 1 << 22) -> dict[str, np.ndarray]:
    """Decode a whole stream into per-event arrays plus stream statistics."""
    words = np.asarray(words, dtype=np.uint32)
    kinds = classify(words)
    ctx = column_context(words, kinds)
    group_index = np.flatnonzero(kinds["group"])
    parts = []
    for start in range(0, len(group_index), chunk_words):
        sel = group_index[start : start + chunk_words]
        parts.append(
            expand_groups(words[sel], ctx["column"][sel], ctx["frame8"][sel],
                          ctx["mirror"][sel], ctx["gframe"][sel], ctx["has_context"][sel])
        )
    if parts:
        events = {key: np.concatenate([p[key] for p in parts]) for key in parts[0]}
    else:
        events = {k: np.zeros(0, dtype=t) for k, t in
                  [("x", np.uint16), ("y", np.uint16), ("pol", np.uint8),
                   ("frame8", np.uint8), ("gframe", np.int32), ("ctx", bool)]}

    orphan = group_index[~ctx["has_context"][group_index]]
    stats = {
        "words": int(len(words)),
        "columns": int(kinds["column"].sum()),
        "group_words": int(kinds["group"].sum()),
        "timestamps": int(kinds["timestamp"].sum()),
        "frame_ends": int(kinds["frame_end"].sum()),
        "unknown_words": int(kinds["unknown"].sum()),
        "events": int(len(events["x"])),
        "group_words_before_first_column": int(len(orphan)),
        "events_before_first_column": int(sum(bin(int(w) & 0xFFFF).count("1") for w in words[orphan])),
        "first_gframe": ctx["first_gframe"],
        "last_gframe": int(ctx["gframe"][-1]) if len(words) else 0,
    }
    return {**events, "stats": stats}


def frame_times(words: np.ndarray) -> np.ndarray:
    """Timestamp pairs as seconds: high word = ms counter, bit23 word = us."""
    kinds = classify(words)
    stamps = words[kinds["timestamp"]] & 0x3FFFFFF
    ms = stamps[(stamps >> 23) == 0].astype(np.int64)
    us = (stamps[(stamps >> 23) == 1] & 0x7FFFFF).astype(np.int64)
    count = min(len(ms), len(us))
    return (ms[:count] * 1000 + us[:count]) * 1e-6


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("stream", type=Path)
    args = parser.parse_args()
    words = load_words(args.stream)
    result = decode(words)
    for key, value in result["stats"].items():
        print(f"{key:28s} {value}")
    times = frame_times(words)
    if len(times) > 1:
        print(f"{'duration_s':28s} {times[-1] - times[0]:.4f}")
        print(f"{'frame_rate_hz':28s} {(len(times) - 1) / (times[-1] - times[0]):.1f}")


if __name__ == "__main__":
    main()
