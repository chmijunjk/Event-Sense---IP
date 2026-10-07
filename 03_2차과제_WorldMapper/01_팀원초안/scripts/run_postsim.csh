#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

set cell_model = pdk/gsclib045_all_v4.7/gsclib045/verilog/slow_vdd1v0_basicCells.v
set netlist = reports/innovus/dvs_world_mapper_top_postroute.v
set sdf = reports/innovus/dvs_world_mapper_top_postroute.sdf

mkdir -p reports/postsim
rm -rf reports/postsim/xcelium.d reports/postsim/xrun.log

xrun -64bit -sv -access +rwc \
    -timescale 1ns/1ps \
    -xmlibdirname reports/postsim/xcelium.d \
    -logfile reports/postsim/xrun.log \
    +neg_tchk \
    -sdf_cmd_file scripts/postsim.sdf_cmd \
    $cell_model $netlist tb/tb_dvs_world_mapper_postsim.sv

if ($status != 0) exit 1
grep -q WORLD_MAPPER_POSTSIM_PASS reports/postsim/xrun.log
if ($status != 0) exit 2
echo WORLD_MAPPER_POSTSIM_RUN_PASS
