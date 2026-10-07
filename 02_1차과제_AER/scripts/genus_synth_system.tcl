# Cadence Genus flow for the comparable 16x16 AER system tops.
#
# Required:
#   setenv AER_TOP aer_v0_top | aer_v1_top | aer_v1_fifo_top |
#                      aer_v1_row_top | aer_v2_top
# Optional:
#   setenv AER_CLOCK_NS 10.0
#   setenv AER_LIB_PATH /absolute/path/to/library.lib

if {![info exists ::env(AER_TOP)] || $::env(AER_TOP) eq ""} {
    puts "ERROR: AER_TOP is required"
    exit 2
}
set top $::env(AER_TOP)

set allowed_tops [list \
    aer_v0_top \
    aer_v1_top \
    aer_v1_fifo_top \
    aer_v1_row_top \
    aer_v2_top]
if {[lsearch -exact $allowed_tops $top] < 0} {
    puts "ERROR: unsupported AER_TOP '$top'"
    exit 2
}

if {[info exists ::env(AER_CLOCK_NS)] && $::env(AER_CLOCK_NS) ne ""} {
    set clock_ns $::env(AER_CLOCK_NS)
} else {
    set clock_ns 10.0
}
if {[catch {expr {double($clock_ns)}} parsed_clock] || $parsed_clock <= 0.0} {
    puts "ERROR: AER_CLOCK_NS must be a positive number"
    exit 2
}
set clock_ns [format %.3f $parsed_clock]
set clock_tag [string map {. p} $clock_ns]

set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports genus_system $top clock_${clock_tag}ns]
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

set rtl_files [list \
    [file join $project_root rtl aer_flat_core.v] \
    [file join $project_root rtl aer_v0_top.v] \
    [file join $project_root rtl aer_v1_top.v] \
    [file join $project_root rtl aer_event_fifo.v] \
    [file join $project_root rtl aer_v1_fifo_top.v] \
    [file join $project_root rtl aer_row_batcher.v] \
    [file join $project_root rtl aer_flat_burst_tx.v] \
    [file join $project_root rtl aer_v1_row_top.v] \
    [file join $project_root rtl aer_frame_tx.v] \
    [file join $project_root rtl aer_v2_top.v]]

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

create_clock -name clk -period $clock_ns [get_ports clk]
set_clock_uncertainty 0.1 [get_clocks clk]
set data_inputs [remove_from_collection [all_inputs] [get_ports clk]]
set_input_delay 1.0 -clock [get_clocks clk] $data_inputs
set_output_delay 1.0 -clock [get_clocks clk] [all_outputs]

syn_generic
syn_map
syn_opt

report_area > [file join $report_dir area.rpt]
report_timing -max_paths 20 > [file join $report_dir timing.rpt]
report_power > [file join $report_dir power_vectorless.rpt]
report_qor > [file join $report_dir qor.rpt]

write_hdl > [file join $report_dir ${top}_mapped.v]
write_sdc > [file join $report_dir ${top}_mapped.sdc]

set metadata_channel [open [file join $report_dir run_metadata.txt] w]
puts $metadata_channel "top=$top"
puts $metadata_channel "clock_ns=$clock_ns"
puts $metadata_channel "library=$library_file"
puts $metadata_channel "power_mode=vectorless"
puts $metadata_channel "boundary=transmitter_only"
close $metadata_channel

puts "AER_SYSTEM_SYNTH_COMPLETE top=$top clock_ns=$clock_ns reports=$report_dir"
exit

