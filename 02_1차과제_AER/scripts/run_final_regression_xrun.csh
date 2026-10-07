#!/bin/csh -f

# Cross-simulator regression for the final AER submission RTL and TB set.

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
set report_dir = "$project_root/reports"
set build_root = "$project_root/build/xrun/final_regression"

mkdir -p "$report_dir"
if (-d "$build_root") then
    rm -rf "$build_root"
endif
mkdir -p "$build_root"

# 1) V0 fixed-priority versus V1 flat round-robin.
set case_dir = "$build_root/flat_compare"
set log_file = "$report_dir/flat_compare_xrun_final.log"
mkdir -p "$case_dir"
rm -f "$log_file"
cd "$case_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_flat_core.v" \
    "$project_root/rtl/aer_v0_top.v" \
    "$project_root/rtl/aer_v1_top.v" \
    "$project_root/tb/tb_aer_flat_compare.sv" \
    -top tb_aer_flat_compare -l "$log_file"
if ($status != 0) then
    echo "ERROR: flat comparison failed"
    exit 1
endif
grep -q AER_FLAT_COMPARE_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: flat comparison PASS marker missing"
    exit 1
endif

# 2) V1 round-robin plus depth-4 event FIFO.
set case_dir = "$build_root/v1_fifo"
set log_file = "$report_dir/v1_fifo_xrun.log"
mkdir -p "$case_dir"
rm -f "$log_file"
cd "$case_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_flat_core.v" \
    "$project_root/rtl/aer_event_fifo.v" \
    "$project_root/rtl/aer_v1_fifo_top.v" \
    "$project_root/tb/tb_aer_v1_fifo.sv" \
    -top tb_aer_v1_fifo -l "$log_file"
if ($status != 0) then
    echo "ERROR: V1 FIFO test failed"
    exit 1
endif
grep -q AER_V1_FIFO_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: V1 FIFO PASS marker missing"
    exit 1
endif

# 3) Standalone V2 codec grammar and compression sweep.
set case_dir = "$build_root/v2_codec"
set log_file = "$report_dir/v2_codec_xrun_final.log"
mkdir -p "$case_dir"
rm -f "$log_file"
cd "$case_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_frame_tx.v" \
    "$project_root/rtl/aer_frame_rx.v" \
    "$project_root/tb/tb_aer_frame_codec.sv" \
    -top tb_aer_frame_codec -l "$log_file"
if ($status != 0) then
    echo "ERROR: V2 codec test failed"
    exit 1
endif
grep -q AER_CODEC_TEST_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: V2 codec PASS marker missing"
    exit 1
endif

# 4) Non-power-of-two malformed-frame and recovery coverage.
set case_dir = "$build_root/rx_malformed"
set log_file = "$report_dir/rx_malformed_xrun.log"
mkdir -p "$case_dir"
rm -f "$log_file"
cd "$case_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_frame_rx.v" \
    "$project_root/tb/tb_aer_frame_rx_malformed.sv" \
    -top tb_aer_frame_rx_malformed -l "$log_file"
if ($status != 0) then
    echo "ERROR: malformed-frame test failed"
    exit 1
endif
grep -q AER_RX_MALFORMED_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: malformed-frame PASS marker missing"
    exit 1
endif

# 5) Common row scheduler: flat V1 channel versus framed V2 channel.
set case_dir = "$build_root/integrated_compare"
set log_file = "$report_dir/integrated_compare_xrun.log"
mkdir -p "$case_dir"
rm -f "$log_file"
cd "$case_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_row_batcher.v" \
    "$project_root/rtl/aer_flat_burst_tx.v" \
    "$project_root/rtl/aer_frame_tx.v" \
    "$project_root/rtl/aer_frame_rx.v" \
    "$project_root/rtl/aer_v1_row_top.v" \
    "$project_root/rtl/aer_v2_top.v" \
    "$project_root/tb/tb_aer_integrated_compare.sv" \
    -top tb_aer_integrated_compare -l "$log_file"
if ($status != 0) then
    echo "ERROR: integrated V1/V2 comparison failed"
    exit 1
endif
grep -q AER_INTEGRATED_COMPARE_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: integrated comparison PASS marker missing"
    exit 1
endif

cd "$project_root"
echo "AER_FINAL_XRUN_PASS cases=5 reports=$report_dir"

