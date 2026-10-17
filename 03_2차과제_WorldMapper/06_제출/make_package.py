#!/usr/bin/env python3
"""Assemble the phase-2 result folder NEXUS_2차_결과물 and its ZIP.

  python3 make_package.py <fs_reports_rtl_area.tgz | reports/rtl_area> [--video 영상.mp4] [--out DIR]

The presentation, RTL, testbenches, scripts and documents come from this
repository; the Genus, Innovus and post-sim results come from the server
report pack (04_RTL보완/server/pack_reports.csh).  The folder layout is the
one described in the one-page guide (make_guide.py).  Writes
<out>/NEXUS_2차_결과물/ with MANIFEST.txt (SHA-256 and size of every file)
and <out>/NEXUS_2차_결과물.zip.  A missing file stops the ZIP unless
--allow-missing is given.
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PHASE2 = HERE.parent
BUNDLE = PHASE2 / "04_RTL보완"
WORLDMAP = PHASE2 / "03_월드맵"
DECK = PHASE2 / "05_발표자료"
NAME = "NEXUS_2차_결과물"
RECORDINGS = ["2026-09-22-16-42-32-DELTA", "2026-09-22-16-42-44-DELTA", "2026-09-15-14-27-41-DELTA"]
GENUS = ["qor.rpt", "area.rpt", "block_area.rpt", "timing.rpt", "power_vectorless.rpt", "gates.rpt",
         "check_design.rpt", "design_rules.rpt", "clock_gating.rpt", "genus.log",
         "dvs_world_mapper_top_mapped.sdc"]
INNOVUS = ["area.rpt", "power.rpt", "design.rpt", "drc.rpt", "connectivity.rpt", "innovus.log",
           "innovus_stdout.log", "mmmc.tcl"]
POSTSIM = ["xrun.log", "compare.txt", "sdf.cmd", "roll12_applied.csv"]


def files(src: Path, pattern: str = "*"):
    return sorted(p for p in src.rglob(pattern) if p.is_file())


def items(rep: Path, video: Path | None):
    """(destination, source) pairs; rep is the server reports/<tag> folder."""
    yield "00_제출안내_NEXUS.pdf", HERE / "NEXUS_2차_제출안내.pdf"

    yield "01_발표자료/NEXUS_2차_발표.pptx", DECK / "NEXUS_2차_발표.pptx"
    yield "01_발표자료/NEXUS_2차_발표대본.txt", DECK / "NEXUS_2차_발표대본.md"
    if video:
        yield f"01_발표자료/NEXUS_2차_발표영상{video.suffix}", video

    for f in files(BUNDLE / "rtl_area", "*.sv"):
        yield f"02_회로도/rtl/{f.name}", f
    for f in files(HERE / "img", "블록도_*.png"):
        yield f"02_회로도/{f.name}", f
    yield "02_회로도/dvs_world_mapper_top_mapped.v", rep / "genus/dvs_world_mapper_top_mapped.v"

    for f in files(BUNDLE / "tb", "*.sv"):
        yield f"03_기능점검/tb/{f.name}", f
    for n in ["directed.log", "stream.log", "compare.txt"]:
        yield f"03_기능점검/Xcelium_RTL/{n}", rep / "rtl_sim" / n
    for f in files(BUNDLE / "results/official", "*.log"):
        yield f"03_기능점검/공식녹화_비트비교/{f.name}", f
    for rec in RECORDINGS:
        for kind in ["worldmap.jpg", "raw_vs_world.jpg", "pose.png"]:
            yield f"03_기능점검/공식녹화_worldmap/{rec}_{kind}", WORLDMAP / "results" / rec / f"{rec}_{kind}"

    for n in GENUS:
        yield f"04_합성/{n}", rep / "genus" / n

    inv = rep / "innovus"
    for n in ["dvs_world_mapper_top.gds", "dvs_world_mapper_top.def",
              "dvs_world_mapper_top_postroute.v", "dvs_world_mapper_top_postroute.sdf"]:
        yield f"05_Layout/{n}", inv / n
    yield "05_Layout/layout.png", HERE / "img" / "layout.png"
    for n in INNOVUS:
        yield f"05_Layout/보고서/{n}", inv / n
    for sub in ["timing_setup", "timing_hold"]:
        found = files(inv / sub)
        for f in found:
            yield f"05_Layout/보고서/{sub}/{f.relative_to(inv / sub)}", f
        if not found:
            yield f"05_Layout/보고서/{sub}/", inv / sub

    for corner, mtm in [("slow", "MAX"), ("fast", "MIN")]:
        for n in POSTSIM:
            yield f"06_PostSim/{corner}_{mtm}/{n}", rep / f"postsim_{corner}" / n

    yield "07_설계분석/summary.txt", rep / "summary.txt"
    yield "07_설계분석/설계설명_RTL보완.md", BUNDLE / "README.md"
    yield "07_설계분석/서버흐름.md", BUNDLE / "server/README.md"
    yield "07_설계분석/월드맵_처리과정.md", WORLDMAP / "README.md"

    # 08 keeps the repository layout, so run_flow.csh and run_rtl.py work as is.
    for sub in ["rtl_area", "tb", "sim"]:
        for f in files(BUNDLE / sub):
            yield f"08_재현스크립트/04_RTL보완/{f.relative_to(BUNDLE)}", f
    for f in files(BUNDLE / "server"):
        if "results" not in f.relative_to(BUNDLE / "server").parts:
            yield f"08_재현스크립트/04_RTL보완/{f.relative_to(BUNDLE)}", f
    yield "08_재현스크립트/04_RTL보완/README.md", BUNDLE / "README.md"
    for f in files(WORLDMAP / "scripts"):
        if "__pycache__" not in f.parts:
            yield f"08_재현스크립트/03_월드맵/{f.relative_to(WORLDMAP)}", f
    for rec in RECORDINGS:  # per-frame orientation fed to the RTL (run_rtl.py --cfg)
        yield f"08_재현스크립트/03_월드맵/results/{rec}/{rec}_cfg.csv", WORLDMAP / "results" / rec / f"{rec}_cfg.csv"
    yield "08_재현스크립트/03_월드맵/README.md", WORLDMAP / "README.md"


def server_reports(src: Path, tmp: Path, tag: str) -> Path:
    if src.is_dir():
        return src
    with tarfile.open(src) as tar:
        tar.extractall(tmp, filter="data")
    hits = sorted(tmp.rglob("summary.txt"))
    for h in hits:
        if h.parent.name == tag:
            return h.parent
    if hits:
        return hits[0].parent
    sys.exit(f"no summary.txt in {src}")


def render_layout(rep: Path) -> None:
    def_file = rep / "innovus/dvs_world_mapper_top.def"
    if def_file.is_file():
        subprocess.run([sys.executable, str(HERE / "render_layout.py"), str(def_file),
                        str(HERE / "img/layout.png")], check=True)


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("reports", type=Path, help="fs_reports_<tag>.tgz or its reports/<tag> folder")
    ap.add_argument("--tag", default="rtl_area")
    ap.add_argument("--video", type=Path)
    ap.add_argument("--out", type=Path, default=Path("."))
    ap.add_argument("--allow-missing", action="store_true")
    args = ap.parse_args()

    with tempfile.TemporaryDirectory() as tmp:
        rep = server_reports(args.reports, Path(tmp), args.tag)
        render_layout(rep)
        root = args.out / NAME
        if root.exists():
            shutil.rmtree(root)
        missing = []
        for dest, src in items(rep, args.video):
            if not src.exists() or (dest.endswith("/") and not any(src.iterdir())):
                missing.append(f"{dest}  <-  {src}")
                continue
            target = root / dest
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, target)

    if not args.video:
        print("NOTE no --video: 01_발표자료 has no presentation video yet")
    for m in missing:
        print("MISSING", m)

    paths = sorted(p for p in root.rglob("*") if p.is_file())
    lines = [f"{sha256(p)}  {p.stat().st_size:>10}  {p.relative_to(root).as_posix()}" for p in paths]
    (root / "MANIFEST.txt").write_text(
        "# SHA-256, bytes, path of every file in this folder (make_package.py)\n"
        + "\n".join(lines) + "\n", encoding="utf-8")
    total = sum(p.stat().st_size for p in paths)
    print(f"PACKAGE {root} files={len(paths) + 1} bytes={total:,}")

    if missing and not args.allow_missing:
        print("PACKAGE_INCOMPLETE no ZIP written")
        sys.exit(1)
    zpath = args.out / f"{NAME}.zip"
    stored = {".zip", ".gz", ".tgz", ".jpg", ".png", ".pptx", ".mp4", ".mov"}
    with zipfile.ZipFile(zpath, "w") as z:
        for p in sorted(root.rglob("*")):
            if p.is_file():
                z.write(p, Path(NAME) / p.relative_to(root),
                        zipfile.ZIP_STORED if p.suffix.lower() in stored else zipfile.ZIP_DEFLATED)
    print(f"ZIP {zpath} bytes={zpath.stat().st_size:,}")


if __name__ == "__main__":
    main()
