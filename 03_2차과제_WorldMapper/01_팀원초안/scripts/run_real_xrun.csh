#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

mkdir -p reports/real_data_sim
rm -rf reports/real_data_sim/xcelium.d reports/real_data_sim/xrun.log

xrun -64bit -sv -access +rwc \
    -timescale 1ns/1ps \
    -incdir vectors \
    -xmlibdirname reports/real_data_sim/xcelium.d \
    -logfile reports/real_data_sim/xrun.log \
    rtl/delta_packet_decoder.sv \
    rtl/world_coord_mapper_3mul.sv \
    rtl/dvs_world_mapper_top.sv \
    tb/tb_dvs_world_mapper_real.sv

if ($status != 0) exit 1
grep -q WORLD_MAPPER_REAL_DATA_PASS reports/real_data_sim/xrun.log
if ($status != 0) exit 2
echo WORLD_MAPPER_REAL_SIM_PASS
