#!/bin/csh -f

source ~/control_digi.cshrc

set script_dir = $0:h
if ("$script_dir" == "$0") then
    set script_dir = .
endif
set project_root = `cd "$script_dir/.." && pwd`

cd "$project_root"

foreach top (aer_frame_tx aer_frame_rx)
    mkdir -p "reports/genus/$top"
    setenv AER_TOP $top
    genus -batch -files scripts/genus_synth_v2.tcl \
        -log "reports/genus/$top/genus"
    if ($status != 0) then
        echo "ERROR: Genus failed for $top"
        exit 1
    endif
end

echo "AER_V2_GENUS_PASS"
