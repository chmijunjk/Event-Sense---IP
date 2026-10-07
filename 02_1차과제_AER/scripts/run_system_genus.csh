#!/bin/csh -f

# Final 100 MHz Genus run for all AER comparison tops. A PASS marker is only
# created after report existence, design-link, TNS, and violating-path checks.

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
set genus_script = "$project_root/scripts/genus_synth_system.tcl"

if (! -f "$genus_script") then
    echo "ERROR: Genus Tcl script not found: $genus_script"
    exit 2
endif

set clock_ns = 10.0
set clock_tag = 10p000
setenv AER_CLOCK_NS $clock_ns
cd "$project_root"

foreach top (aer_v0_top aer_v1_top aer_v1_fifo_top aer_v1_row_top aer_v2_top)
    set report_dir = "$project_root/reports/genus_system/$top/clock_${clock_tag}ns"
    if (-d "$report_dir") then
        rm -rf "$report_dir"
    endif
    mkdir -p "$report_dir"

    setenv AER_TOP $top
    genus -batch -files "$genus_script" -log "$report_dir/genus"
    set run_status = $status
    if ($run_status != 0) then
        echo "ERROR: Genus failed for $top with status $run_status"
        unsetenv AER_TOP
        unsetenv AER_CLOCK_NS
        exit $run_status
    endif

    foreach report_file (check_design.rpt area.rpt timing.rpt power_vectorless.rpt qor.rpt run_metadata.txt)
        if (! -f "$report_dir/$report_file") then
            echo "ERROR: missing $report_file for $top"
            unsetenv AER_TOP
            unsetenv AER_CLOCK_NS
            exit 1
        endif
    end

    grep -q "No unresolved references" "$report_dir/check_design.rpt"
    if ($status != 0) then
        echo "ERROR: unresolved-reference check failed for $top"
        unsetenv AER_TOP
        unsetenv AER_CLOCK_NS
        exit 1
    endif
    grep -q "No empty modules" "$report_dir/check_design.rpt"
    if ($status != 0) then
        echo "ERROR: empty-module check failed for $top"
        unsetenv AER_TOP
        unsetenv AER_CLOCK_NS
        exit 1
    endif
    grep -Eq '^Total[[:space:]]+0\.0[[:space:]]+0' "$report_dir/qor.rpt"
    if ($status != 0) then
        echo "ERROR: timing closure check failed for $top at ${clock_ns}ns"
        unsetenv AER_TOP
        unsetenv AER_CLOCK_NS
        exit 1
    endif

    set marker_file = "$report_dir/timing_pass.marker"
    echo "AER_SYSTEM_TIMING_PASS top=$top clock_ns=$clock_ns power=vectorless" > "$marker_file"
    echo "AER_SYSTEM_TOP_PASS top=$top reports=$report_dir"
end

unsetenv AER_TOP
unsetenv AER_CLOCK_NS
echo "AER_SYSTEM_GENUS_PASS clock_ns=$clock_ns"

