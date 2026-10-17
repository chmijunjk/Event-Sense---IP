#!/bin/csh -f
# Pack the reports of one flow run for sending back:
#   csh server/pack_reports.csh [tag]      (tag = rtl_dir name, default rtl)
# Writes fs_reports_<tag>.tgz in the bundle folder.  Simulator databases,
# compiled SDF, the saved Innovus database, SPEF and the 9 MB output dumps are
# left out; the summary, all reports, logs, netlist, SDF, DEF and GDS go in.

set nonomatch
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set bundle = `cd "$script_dir/.." && pwd`
cd "$bundle"
set tag = rtl
if ($#argv >= 1) then
    set tag = "$argv[1]"
endif
if (! -d "reports/$tag") then
    echo "no reports/$tag"
    exit 1
endif
tar czf "fs_reports_$tag.tgz" \
    --exclude='xcelium*.d' --exclude='*.sdf.X' --exclude='*.enc.dat' \
    --exclude='*.spef' --exclude='roll12*.hex' \
    "reports/$tag"
ls -l "fs_reports_$tag.tgz"
