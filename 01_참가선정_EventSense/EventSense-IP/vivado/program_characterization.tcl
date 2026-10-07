if {![info exists ::env(EVENTSENSE_REPO_DIR)]} {
    error "EVENTSENSE_REPO_DIR is not set"
}
set bitfile [file join $::env(EVENTSENSE_REPO_DIR) bitstreams eventsense_ad1_characterization_top.bit]
if {![file exists $bitfile]} {
    error "Bitstream not found: $bitfile"
}

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set devices [get_hw_devices -filter {PART == xc7a35t_0}]
if {[llength $devices] == 0} {
    set devices [get_hw_devices xc7a35t_0]
}
if {[llength $devices] == 0} {
    error "Basys 3 xc7a35t_0 not found"
}
set device [lindex $devices 0]
current_hw_device $device
refresh_hw_device $device
set_property PROGRAM.FILE $bitfile $device
program_hw_devices $device
refresh_hw_device $device
puts "CODEX_PROGRAM_RESULT=PASS"
puts "CODEX_PROGRAM_BITFILE=$bitfile"
close_hw_manager
exit 0
