# Cadence Genus synthesis flow for one flat-address AER comparison top.
#
# Required environment on the contest server:
#   source ~/control_digi.cshrc
#   setenv AER_TOP aer_v0_top        # or aer_v1_top
#
# Optional library override:
#   setenv AER_LIB_PATH /absolute/path/to/library.lib

if {![info exists ::env(AER_TOP)] || $::env(AER_TOP) eq ""} {
    puts "ERROR: AER_TOP must be set to aer_v0_top or aer_v1_top"
    exit 2
}
set top $::env(AER_TOP)

if {$top ne "aer_v0_top" && $top ne "aer_v1_top"} {
    puts "ERROR: AER_TOP must be aer_v0_top or aer_v1_top"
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

set sdc_file [file join $script_dir v2_codec.sdc]
if {![file exists $sdc_file]} {
    puts "ERROR: shared 100 MHz SDC not found: $sdc_file"
    exit 2
}

set rtl_files [list \
    [file join $project_root rtl aer_flat_core.v] \
    [file join $project_root rtl aer_v0_top.v] \
    [file join $project_root rtl aer_v1_top.v]]

foreach rtl_file $rtl_files {
    if {![file exists $rtl_file]} {
        puts "ERROR: RTL source not found: $rtl_file"
        exit 2
    }
}

set_db init_lib_search_path [list [file dirname $library_file]]
set_db library [list $library_file]

read_hdl -sv $rtl_files
elaborate $top

check_design -unresolved > [file join $report_dir check_design.rpt]
read_sdc $sdc_file

syn_generic
syn_map
syn_opt

report_area > [file join $report_dir area.rpt]
report_timing -max_paths 20 > [file join $report_dir timing.rpt]
report_power > [file join $report_dir power_vectorless.rpt]
report_qor > [file join $report_dir qor.rpt]

write_hdl > [file join $report_dir ${top}_mapped.v]
write_sdc > [file join $report_dir ${top}_mapped.sdc]

set pass_text "AER_FLAT_GENUS_SYNTH_PASS top=$top library=$library_file sdc=$sdc_file"
set marker_channel [open [file join $report_dir synth_pass.marker] w]
puts $marker_channel $pass_text
close $marker_channel
puts $pass_text
exit

