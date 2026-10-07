# Cadence Genus synthesis flow for the standalone AER V2 codec blocks.
#
# Required environment on the SNU contest server:
#   source ~/control_digi.cshrc
#   setenv AER_TOP aer_frame_tx    # or aer_frame_rx
#
# Optional:
#   setenv AER_LIB_PATH /absolute/path/to/library.lib

if {![info exists ::env(AER_TOP)] || $::env(AER_TOP) eq ""} {
    set top aer_frame_tx
} else {
    set top $::env(AER_TOP)
}

if {$top ne "aer_frame_tx" && $top ne "aer_frame_rx"} {
    puts "ERROR: AER_TOP must be aer_frame_tx or aer_frame_rx"
    exit 2
}

set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports genus $top]
file mkdir $report_dir

if {[info exists ::env(AER_LIB_PATH)] && $::env(AER_LIB_PATH) ne ""} {
    set library_file [file normalize $::env(AER_LIB_PATH)]
} else {
    set library_file [file join $project_root pdk gsclib045_all_v4.7 gsclib045 \
        timing slow_vdd1v0_basicCells.lib]
}

if {![file exists $library_file]} {
    puts "ERROR: Liberty file not found: $library_file"
    exit 2
}

set_db init_lib_search_path [list [file dirname $library_file]]
set_db library [list $library_file]

read_hdl -sv [list \
    [file join $project_root rtl aer_frame_tx.v] \
    [file join $project_root rtl aer_frame_rx.v]]
elaborate $top

check_design -unresolved > [file join $report_dir check_design.rpt]
read_sdc [file join $script_dir v2_codec.sdc]

syn_generic
syn_map
syn_opt

report_area > [file join $report_dir area.rpt]
report_timing -max_paths 20 > [file join $report_dir timing.rpt]
report_power > [file join $report_dir power_vectorless.rpt]
report_qor > [file join $report_dir qor.rpt]

write_hdl > [file join $report_dir ${top}_mapped.v]
write_sdc > [file join $report_dir ${top}_mapped.sdc]

puts "AER_GENUS_SYNTH_PASS top=$top library=$library_file"
exit
