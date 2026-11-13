#!/usr/bin/env python3
"""Generic-gate area estimate of the RTL variants with Yosys.

Not the contest library: Yosys maps each design to simple gates
(synth -flatten, abc -g ...), and every gate and flop is weighted by the
area of the matching NanGate45 X1 cell relative to NAND2_X1.  Enable flops
count as a flop plus a MUX2.  The point is the difference between variants;
Genus with gsclib045 gives the real numbers.

  python3 yosys_area.py [--out area_estimate_yosys.json]
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
VARIANTS = {
    "draft": HERE.parent / "01_팀원초안" / "rtl",
    "frame_sync": HERE / "rtl",
    "frame_sync_area": HERE / "rtl_area",
}
# NanGate45 X1 areas / NAND2_X1 (0.798 um^2).
WEIGHTS = {
    "$_NOT_": 0.67, "$_NAND_": 1.0, "$_NOR_": 1.0,
    "$_AND_": 1.33, "$_OR_": 1.33, "$_ANDNOT_": 1.33, "$_ORNOT_": 1.33,
    "$_XOR_": 2.0, "$_XNOR_": 2.0, "$_MUX_": 2.33,
    "dff": 5.67,            # DFF_X1
    "dff_reset": 6.67,      # DFFR_X1 / DFFS_X1
    "dff_enable": 8.0,      # DFF_X1 + MUX2_X1
    "dff_reset_enable": 9.0,
}
SCRIPT = ("read_verilog -sv {files}; synth -flatten -top dvs_world_mapper_top; "
          "abc -g AND,NAND,OR,NOR,XOR,XNOR,ANDNOT,ORNOT,MUX; opt_clean; tee -q -o {stat} stat")


def flop_weight(cell: str) -> float:
    # $_DFF_P_, $_DFF_PN0_, $_DFFE_PP_, $_DFFE_PN0P_, ...
    enable = cell.startswith("$_DFFE_")
    reset = bool(re.match(r"\$_DFFE?_[PN][PN][01]", cell))
    if enable and reset:
        return WEIGHTS["dff_reset_enable"]
    if enable:
        return WEIGHTS["dff_enable"]
    return WEIGHTS["dff_reset"] if reset else WEIGHTS["dff"]


def estimate(rtl_dir: Path) -> dict:
    files = " ".join(str(f) for f in sorted(rtl_dir.glob("*.sv")))
    with tempfile.TemporaryDirectory() as tmp:
        stat = Path(tmp) / "stat.txt"
        subprocess.run(["yosys", "-q", "-p", SCRIPT.format(files=files, stat=stat)],
                       capture_output=True, text=True, check=True)
        log = stat.read_text()
    cells = {m.group(1): int(m.group(2))
             for m in re.finditer(r"^\s+(\$_\w+_)\s+(\d+)$", log, re.M)}
    flops = {c: n for c, n in cells.items() if c.startswith("$_DFF")}
    logic = {c: n for c, n in cells.items() if c not in flops}
    unknown = [c for c in logic if c not in WEIGHTS]
    if unknown:
        raise SystemExit(f"no weight for {unknown}")
    nand2 = sum(n * WEIGHTS[c] for c, n in logic.items()) + \
        sum(n * flop_weight(c) for c, n in flops.items())
    return {"flops": sum(flops.values()), "logic_cells": sum(logic.values()),
            "nand2_eq": round(nand2, 1), "cells": cells}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=HERE / "area_estimate_yosys.json")
    args = parser.parse_args()
    version = subprocess.run(["yosys", "-V"], capture_output=True, text=True).stdout.strip()
    result = {"tool": f"{version}; synth -flatten, abc generic gates, NanGate45 X1 areas "
                      "relative to NAND2_X1 (not the contest library)",
              "weights": WEIGHTS, "variants": {}}
    base = None
    for name, rtl_dir in VARIANTS.items():
        r = estimate(rtl_dir)
        if base is None:
            base = r
        else:
            r["vs_draft"] = {"flops": r["flops"] - base["flops"],
                             "nand2_eq_percent": round(100 * (r["nand2_eq"] / base["nand2_eq"] - 1), 1)}
        result["variants"][name] = r
        print(f"{name:16s} flops={r['flops']:4d} logic={r['logic_cells']:5d} "
              f"nand2_eq={r['nand2_eq']:9.1f} {r.get('vs_draft', '')}")
    args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="ascii")


if __name__ == "__main__":
    main()
