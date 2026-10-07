#!/bin/csh -f

source ~/control_digi.cshrc
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set project_root = `cd "$script_dir/.." && pwd`
cd "$project_root"

xvfb-run -a innovus -files scripts/render_layout.tcl \
    -log reports/innovus/layout_render
