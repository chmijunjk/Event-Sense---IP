#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

mkdir -p reports/innovus
innovus -no_gui -batch -files scripts/innovus_pnr.tcl -log reports/innovus/innovus
if ($status != 0) exit 1
grep -q WORLD_MAPPER_INNOVUS_PASS reports/innovus/innovus.log
if ($status != 0) exit 2
echo WORLD_MAPPER_INNOVUS_RUN_PASS
