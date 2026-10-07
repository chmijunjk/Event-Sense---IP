# Vivado batch synthesis script for EventSense-IP.
# Run from PowerShell after installing Vivado:
# vivado -mode batch -source vivado/run_synth.tcl

set script_dir [file dirname [file normalize [info script]]]
set root_dir [file dirname $script_dir]
set report_dir [file join $root_dir vivado synthesis_reports]

file mkdir $report_dir

read_verilog [file join $root_dir rtl moving_average.v]
read_verilog [file join $root_dir rtl baseline_tracker.v]
read_verilog [file join $root_dir rtl event_detector.v]
read_verilog [file join $root_dir rtl eventsense_top.v]

# Basys 3 uses AMD/Xilinx Artix-7 XC7A35T-1CPG236C.
synth_design -top eventsense_top -part xc7a35tcpg236-1

report_utilization -file [file join $report_dir utilization.rpt]
report_timing_summary -file [file join $report_dir timing_summary.rpt]
report_power -file [file join $report_dir power.rpt]
write_checkpoint -force [file join $report_dir eventsense_synth.dcp]

puts "EventSense-IP synthesis reports written to $report_dir"

