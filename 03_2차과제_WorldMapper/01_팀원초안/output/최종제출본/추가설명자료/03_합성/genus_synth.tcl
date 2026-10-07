set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports genus]
file mkdir $report_dir

set library_file [file join $project_root pdk gsclib045_all_v4.7 gsclib045 timing slow_vdd1v0_basicCells.lib]
if {![file exists $library_file]} {
    puts "ERROR: Liberty file not found: $library_file"
    exit 2
}

set_db init_lib_search_path [list [file dirname $library_file]]
set_db library [list $library_file]
set_db hdl_track_filename_row_col true

# This design has no scan protocol.  Prevent automatic use of scan flops so
# Innovus does not infer incomplete scan chains during placement.
set scan_cells [get_db lib_cells *SDFF*]
if {[llength $scan_cells] > 0} {
    set_db $scan_cells .avoid true
}

read_hdl -sv [list \
    [file join $project_root rtl delta_packet_decoder.sv] \
    [file join $project_root rtl world_coord_mapper_3mul.sv] \
    [file join $project_root rtl dvs_world_mapper_top.sv]]
elaborate dvs_world_mapper_top

check_design -unresolved > [file join $report_dir check_design.rpt]
read_sdc [file join $script_dir constraints.sdc]

syn_generic
syn_map
syn_opt

report_area > [file join $report_dir area.rpt]
report_timing -max_paths 30 > [file join $report_dir timing.rpt]
report_power > [file join $report_dir power_vectorless.rpt]
report_qor > [file join $report_dir qor.rpt]
report_gates > [file join $report_dir gates.rpt]

write_hdl > [file join $report_dir dvs_world_mapper_top_mapped.v]
write_sdc > [file join $report_dir dvs_world_mapper_top_mapped.sdc]
write_sdf -timescale ns -edges check_edge > [file join $report_dir dvs_world_mapper_top_mapped.sdf]

puts "WORLD_MAPPER_GENUS_PASS library=$library_file"
exit
