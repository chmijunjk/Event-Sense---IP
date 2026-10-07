#!/bin/csh -f

if (! -f ~/control_digi.cshrc) then
    echo "ERROR: contest-server Cadence setup not found: ~/control_digi.cshrc"
    exit 2
endif
source ~/control_digi.cshrc

set script_dir = $0:h
if ("$script_dir" == "$0") then
    set script_dir = .
endif
set project_root = `cd "$script_dir/.." && pwd`

cd "$project_root"
mkdir -p reports

xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    rtl/aer_frame_tx.v \
    rtl/aer_frame_rx.v \
    tb/tb_aer_frame_codec.sv \
    -top tb_aer_frame_codec \
    -l reports/v2_codec_xrun.log

set run_status = $status
if ($run_status != 0) then
    echo "ERROR: Xcelium codec test failed with status $run_status"
    exit $run_status
endif

grep -q AER_CODEC_TEST_PASS reports/v2_codec_xrun.log
if ($status != 0) then
    echo "ERROR: Xcelium log does not contain AER_CODEC_TEST_PASS"
    exit 1
endif

echo "AER_V2_XRUN_PASS"
