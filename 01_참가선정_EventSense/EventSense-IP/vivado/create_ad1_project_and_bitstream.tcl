set script_dir [file dirname [file normalize [info script]]]
set repo_dir [file normalize [file join $script_dir ..]]
set build_dir [file join $repo_dir vivado build_ad1]
set project_dir [file join $build_dir eventsense_ad1_project]

# Vivado 2026.1 needs its bundled Tcl app paths available during startup on
# this workstation. Keep these in sync with the verified Basys 3 build flow.
lappend auto_path {C:/AMDDesignTools/2026.1/Vivado/data/XilinxTclStore/support/appinit}
lappend auto_path {C:/AMDDesignTools/2026.1/Vivado/data/XilinxTclStore/support/args}
lappend auto_path {C:/AMDDesignTools/2026.1/Vivado/data/XilinxTclStore/tclapp}

set_param general.maxThreads 1

create_project eventsense_ad1 $project_dir -part xc7a35tcpg236-1 -force

set source_files [list]
lappend source_files [file join $repo_dir rtl moving_average.v]
lappend source_files [file join $repo_dir rtl baseline_tracker.v]
lappend source_files [file join $repo_dir rtl event_detector.v]
lappend source_files [file join $repo_dir rtl eventsense_top.v]
lappend source_files [file join $repo_dir rtl pmod_ad1_spi.v]
lappend source_files [file join $repo_dir rtl uart_tx.v]
lappend source_files [file join $repo_dir rtl event_uart_streamer.v]
lappend source_files [file join $repo_dir fpga basys3 eventsense_ad1_top.v]
add_files -fileset sources_1 $source_files

set xdc_file [file join $repo_dir fpga basys3 basys3_eventsense_ad1.xdc]
add_files -fileset constrs_1 [list $xdc_file]
set_property top eventsense_ad1_top [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 1
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "CODEX_SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
    puts "CODEX_AD1_BIT_RESULT=FAIL"
    exit 1
}

launch_runs impl_1 -to_step write_bitstream -jobs 1
wait_on_run impl_1

set impl_status [get_property STATUS [get_runs impl_1]]
puts "CODEX_IMPL_STATUS=$impl_status"
set bitfile [file join $project_dir eventsense_ad1.runs impl_1 eventsense_ad1_top.bit]
if {[file exists $bitfile]} {
    puts "CODEX_AD1_BIT_RESULT=PASS"
    puts "CODEX_AD1_BIT_FILE=$bitfile"
    exit 0
} else {
    puts "CODEX_AD1_BIT_RESULT=FAIL"
    exit 1
}
