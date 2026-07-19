set script_dir [file dirname [file normalize [info script]]]
if {[info exists ::env(EVENTSENSE_REPO_DIR)]} {
    set repo_dir $::env(EVENTSENSE_REPO_DIR)
} elseif {$argc > 0} {
    set repo_dir [file normalize [lindex $argv 0]]
} else {
    set repo_dir [file normalize [file join $script_dir ..]]
}
set build_dir [file join $repo_dir vivado build_characterization]
set project_dir [file join $build_dir eventsense_characterization_project]

set_param general.maxThreads 1
create_project eventsense_characterization $project_dir -part xc7a35tcpg236-1 -force
set_property source_mgmt_mode None [current_project]

set source_files [list]
lappend source_files [file join $repo_dir rtl moving_average.v]
lappend source_files [file join $repo_dir rtl baseline_tracker.v]
lappend source_files [file join $repo_dir rtl event_detector.v]
lappend source_files [file join $repo_dir rtl eventsense_top.v]
lappend source_files [file join $repo_dir rtl pmod_ad1_spi.v]
lappend source_files [file join $repo_dir rtl uart_tx.v]
lappend source_files [file join $repo_dir rtl characterization_uart_streamer.v]
lappend source_files [file join $repo_dir fpga basys3 eventsense_ad1_characterization_top.v]
foreach source_file $source_files {
    puts "CODEX_SOURCE=$source_file EXISTS=[file exists $source_file]"
}
add_files -norecurse -fileset sources_1 $source_files

set xdc_file [file join $repo_dir fpga basys3 basys3_eventsense_ad1.xdc]
add_files -norecurse -fileset constrs_1 [list $xdc_file]
set_property top eventsense_ad1_characterization_top [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 1
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "CODEX_SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
    puts "CODEX_CHARACTERIZATION_RESULT=FAIL"
    exit 1
}

launch_runs impl_1 -to_step write_bitstream -jobs 1
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "CODEX_IMPL_STATUS=$impl_status"
set bitfile [file join $project_dir eventsense_characterization.runs impl_1 eventsense_ad1_characterization_top.bit]
if {[file exists $bitfile]} {
    file copy -force $bitfile [file join $repo_dir bitstreams eventsense_ad1_characterization_top.bit]
    puts "CODEX_CHARACTERIZATION_RESULT=PASS"
    puts "CODEX_CHARACTERIZATION_BIT_FILE=$bitfile"
    exit 0
} else {
    puts "CODEX_CHARACTERIZATION_RESULT=FAIL"
    exit 1
}
