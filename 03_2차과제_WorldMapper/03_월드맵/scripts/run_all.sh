#!/usr/bin/env bash
# World map pipeline for one or more DELTA recordings.
#   1. worldmap.py   : orientation tracking + bit-exact RTL-model world map
#   2. run_rtl.py    : the draft RTL (Verilator) with the same per-frame cfg,
#                      compared bit for bit, once without and once with stalls
#   3. projective.py : projective (homography) prototype with focal search
# Usage: run_all.sh <out_dir> <recording.zip|.dvs> [...]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
shift
mkdir -p "$out"
for stream in "$@"; do
    name=$(basename "${stream%.*}")
    echo "=== $name ==="
    python3 "$here/worldmap.py" "$stream" --out-dir "$out" | tee "$out/${name}_worldmap.log"
    cfg="$out/$name/${name}_cfg.csv"
    {
        python3 "$here/run_rtl.py" "$stream" --cfg "$cfg"
        python3 "$here/run_rtl.py" "$stream" --cfg "$cfg" --stall 0.1 --seed 5
    } | tee "$out/$name/${name}_rtl.log"
    if [[ "${SKIP_PROJECTIVE:-0}" != "1" ]]; then
        python3 "$here/projective.py" "$stream" --out-dir "$out" | tee "$out/${name}_projective.log"
    fi
done
