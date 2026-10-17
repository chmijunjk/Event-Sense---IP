#!/bin/csh -f
# Collect the numbers of one flow run into <reports>/summary.txt.
#   csh server/summary.csh <reports_dir> <tag>
# Missing reports are listed as such, so it also works after a partial run.

set R = "$argv[1]"
set tag = "$argv[2]"
set S = "$R/summary.txt"
set now = `date +%Y-%m-%d_%H:%M`
set host = `hostname`

echo "NEXUS phase-2 revised RTL: server flow summary" > "$S"
echo "tag=$tag date=$now host=$host" >> "$S"
if ($?FS_RTL_DIR) then
    echo "== RTL files (md5)" >> "$S"
    ( cd "$FS_RTL_DIR" && md5sum *.sv ) >> "$S"
endif

echo "== RTL simulation" >> "$S"
if (-f "$R/rtl_sim/directed.log") then
    grep -h -E 'FRAME_SYNC_TEST_(PASS|FAIL)' "$R/rtl_sim/directed.log" >> "$S"
else
    echo "(not run)" >> "$S"
endif
if (-f "$R/rtl_sim/compare.txt") cat "$R/rtl_sim/compare.txt" >> "$S"

echo "== Genus (slow_vdd1v0, 200 MHz)" >> "$S"
if (-f "$R/genus/qor.rpt") then
    grep -h -E 'Leaf Instance Count|Sequential Instance Count|Combinational Instance Count|^Cell Area|^core_clk' "$R/genus/qor.rpt" >> "$S"
    grep -h -E 'Category|Subtotal' "$R/genus/power_vectorless.rpt" >> "$S"
    if (-f "$R/genus/block_area.rpt") cat "$R/genus/block_area.rpt" >> "$S"
    if (-f "$R/genus/clock_gating.rpt") grep -h -i -E 'gated|ungated|total' "$R/genus/clock_gating.rpt" | head -8 >> "$S"
    grep -h -E 'FS_WARN|FS_GENUS' "$R/genus/genus.log" >> "$S"
else
    echo "(not run)" >> "$S"
endif

echo "== Innovus" >> "$S"
set L = "$R/innovus/innovus.log"
if (-f "$L") then
    if (-f "$R/innovus/fs_mmmc.txt") cat "$R/innovus/fs_mmmc.txt" >> "$S"
    if (-f "$R/innovus/innovus_stdout.log") grep -h -E 'FS_PNR_SCRIPT|FS_SDF_MODE|FS_WARN|FS_ERROR|FS_INNOVUS' "$R/innovus/innovus_stdout.log" >> "$S"
    echo "-- last setup table" >> "$S"
    grep -h -A4 'Setup mode' "$L" | tail -5 >> "$S"
    echo "-- last hold table" >> "$S"
    grep -h -A4 'Hold mode' "$L" | tail -5 >> "$S"
    echo "-- last DRV table" >> "$S"
    grep -h -E '^\|   max_(cap|tran|fanout|length) ' "$L" | tail -4 >> "$S"
    grep -h 'Density:' "$L" | tail -1 >> "$S"
    if (-f "$R/innovus/area.rpt") grep -h -E 'Inst Count|dvs_world_mapper_top' "$R/innovus/area.rpt" | head -2 >> "$S"
    if (-f "$R/innovus/power.rpt") grep -h -E 'Total (Internal|Switching|Leakage) Power|Total Power:' "$R/innovus/power.rpt" >> "$S"
    if (-f "$R/innovus/drc.rpt") grep -h -i 'violation' "$R/innovus/drc.rpt" | head -2 >> "$S"
    if (-f "$R/innovus/connectivity.rpt") grep -h -i -E 'found|problem' "$R/innovus/connectivity.rpt" | head -2 >> "$S"
else
    echo "(not run)" >> "$S"
endif

foreach corner ( slow fast )
    echo "== Post-route simulation, $corner corner" >> "$S"
    if (-f "$R/postsim_$corner/compare.txt") then
        cat "$R/postsim_$corner/compare.txt" >> "$S"
    else
        echo "(not run)" >> "$S"
    endif
end

cat "$S"
