#!/bin/csh -f

# Run the same Genus flow for V0 and V1 so their reports are directly
# comparable. The server setup supplies Genus and the default 45 nm PDK paths.

source ~/control_digi.cshrc

set script_dir = $0:h
if ("$script_dir" == "$0") then
    set script_dir = .
endif
set project_root = `cd "$script_dir/.." && pwd`

set genus_script = "$project_root/scripts/genus_synth_flat.tcl"
set shared_sdc = "$project_root/scripts/v2_codec.sdc"

if (! -f "$genus_script") then
    echo "ERROR: Genus Tcl script not found: $genus_script"
    exit 2
endif
if (! -f "$shared_sdc") then
    echo "ERROR: shared 100 MHz SDC not found: $shared_sdc"
    exit 2
endif

cd "$project_root"

foreach top (aer_v0_top aer_v1_top)
    set report_dir = "$project_root/reports/genus/$top"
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
        exit $run_status
    endif

    set marker_file = "$report_dir/synth_pass.marker"
    if (! -f "$marker_file") then
        echo "ERROR: Genus did not create the PASS marker for $top"
        unsetenv AER_TOP
        exit 1
    endif

    grep -q "AER_FLAT_GENUS_SYNTH_PASS top=$top" "$marker_file"
    if ($status != 0) then
        echo "ERROR: invalid Genus PASS marker for $top"
        unsetenv AER_TOP
        exit 1
    endif

    echo "AER_FLAT_GENUS_TOP_PASS top=$top reports=$report_dir"
end

unsetenv AER_TOP
echo "AER_FLAT_GENUS_PASS"
