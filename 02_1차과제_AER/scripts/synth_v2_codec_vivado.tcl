# FPGA synthesis smoke test for one V2 codec block.
#
# Usage:
#   vivado -mode batch -source scripts/synth_v2_codec_vivado.tcl \
#          -tclargs aer_frame_tx
#
# This is a portability/synthesizability check, not the contest Genus/PDK PPA run.

if {$argc != 1} {
    puts "ERROR: expected one top name: aer_frame_tx or aer_frame_rx"
    exit 2
}

set top [lindex $argv 0]
if {$top ne "aer_frame_tx" && $top ne "aer_frame_rx"} {
    puts "ERROR: unsupported top '$top'"
    exit 2
}

set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports vivado $top]
file mkdir $report_dir

set part "xc7a35tcpg236-1"
if {[info exists ::env(AER_VIVADO_PART)] && $::env(AER_VIVADO_PART) ne ""} {
    set part $::env(AER_VIVADO_PART)
}

set clock_period_ns 10.0
if {[info exists ::env(AER_CLOCK_NS)] && $::env(AER_CLOCK_NS) ne ""} {
    set clock_period_ns $::env(AER_CLOCK_NS)
}

read_verilog [file join $project_root rtl aer_frame_tx.v]
read_verilog [file join $project_root rtl aer_frame_rx.v]

# Load the clock before synthesis so optimization sees the timing target. The
# XDC reads AER_CLOCK_NS too, keeping this script and the reported value aligned.
read_xdc [file join $script_dir v2_codec_smoke.xdc]
synth_design -top $top -part $part -flatten_hierarchy rebuilt

report_utilization -file [file join $report_dir utilization.rpt]
report_timing_summary -delay_type max -max_paths 10 \
    -file [file join $report_dir timing_summary.rpt]
report_power -file [file join $report_dir power_vectorless.rpt]
write_checkpoint -force [file join $report_dir ${top}_synth.dcp]

puts "AER_V2_SYNTH_PASS top=$top part=$part clock_ns=$clock_period_ns"
puts "Reports: $report_dir"
