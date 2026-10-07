#!/bin/csh -f

# Xcelium self-check for the common flat-address V0/V1 comparison.
# Run on the contest server after the Cadence environment is available.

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
set build_dir = "$project_root/build/xrun/flat_compare"
set log_file = "$report_dir/flat_compare_xrun.log"

foreach source_file ("$project_root/rtl/aer_flat_core.v" "$project_root/rtl/aer_v0_top.v" "$project_root/rtl/aer_v1_top.v" "$project_root/tb/tb_aer_flat_compare.sv")
    if (! -f "$source_file") then
        echo "ERROR: required source file not found: $source_file"
        exit 2
    endif
end

mkdir -p "$report_dir"
if (-d "$build_dir") then
    rm -rf "$build_dir"
endif
mkdir -p "$build_dir"
rm -f "$log_file"

cd "$build_dir"
xrun -64bit -sv -access +rwc -timescale 1ns/1ps \
    "$project_root/rtl/aer_flat_core.v" \
    "$project_root/rtl/aer_v0_top.v" \
    "$project_root/rtl/aer_v1_top.v" \
    "$project_root/tb/tb_aer_flat_compare.sv" \
    -top tb_aer_flat_compare \
    -l "$log_file"

set run_status = $status
if ($run_status != 0) then
    echo "ERROR: Xcelium flat comparison failed with status $run_status"
    exit $run_status
endif

grep -q AER_FLAT_COMPARE_PASS "$log_file"
if ($status != 0) then
    echo "ERROR: Xcelium log does not contain AER_FLAT_COMPARE_PASS"
    exit 1
endif

echo "AER_FLAT_XRUN_PASS log=$log_file"
