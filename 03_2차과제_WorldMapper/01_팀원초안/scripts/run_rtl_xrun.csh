#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

mkdir -p reports/rtl_sim
rm -rf reports/rtl_sim/xcelium.d reports/rtl_sim/xrun.history reports/rtl_sim/xrun.log

xrun -64bit -sv -access +rwc \
    -timescale 1ns/1ps \
    -xmlibdirname reports/rtl_sim/xcelium.d \
    -logfile reports/rtl_sim/xrun.log \
    rtl/delta_packet_decoder.sv \
    rtl/world_coord_mapper_3mul.sv \
    rtl/dvs_world_mapper_top.sv \
    tb/tb_dvs_world_mapper.sv

if ($status != 0) exit 1
grep -q WORLD_MAPPER_TEST_PASS reports/rtl_sim/xrun.log
if ($status != 0) exit 2
echo WORLD_MAPPER_RTL_SIM_PASS
