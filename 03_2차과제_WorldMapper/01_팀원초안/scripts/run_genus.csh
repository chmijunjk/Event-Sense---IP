#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

mkdir -p reports/genus
genus -batch -files scripts/genus_synth.tcl -log reports/genus/genus
if ($status != 0) exit 1
grep -q WORLD_MAPPER_GENUS_PASS reports/genus/genus.log
if ($status != 0) exit 2
echo WORLD_MAPPER_GENUS_RUN_PASS
