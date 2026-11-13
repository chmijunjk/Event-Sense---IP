#!/usr/bin/env python3
"""Cross-check delta_stream + mapper_model against the team golden vector."""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np

from delta_stream import decode, load_words
from mapper_model import map_rtl, pack

DRAFT = Path(__file__).resolve().parents[2] / "01_팀원초안" / "vectors"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--packets", type=Path, default=DRAFT / "delta_packets.hex")
    parser.add_argument("--expected", type=Path, default=DRAFT / "delta_expected.hex")
    args = parser.parse_args()

    events = decode(load_words(args.packets))
    wx, wy, valid = map_rtl(events["x"], events["y"], 16384, 0, 2048, 1024)
    got = pack(events["frame8"][valid], events["pol"][valid], wx[valid], wy[valid])
    expected = load_words(args.expected)
    match = len(got) == len(expected) and bool(np.array_equal(got, expected))
    print(f"decoded={events['stats']['events']} mapped={len(got)} "
          f"expected={len(expected)} exact_match={match}")
    if not match:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
