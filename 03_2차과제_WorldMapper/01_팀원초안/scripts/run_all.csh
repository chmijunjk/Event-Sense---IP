#!/bin/csh -f

set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

csh scripts/run_rtl_xrun.csh
if ($status != 0) exit 1
csh scripts/run_genus.csh
if ($status != 0) exit 2
csh scripts/run_innovus.csh
if ($status != 0) exit 3
csh scripts/run_postsim.csh
if ($status != 0) exit 4

echo WORLD_MAPPER_FULL_FLOW_PASS
