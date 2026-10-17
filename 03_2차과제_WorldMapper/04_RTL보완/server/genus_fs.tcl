# Genus synthesis of a revised RTL folder.  Same settings as the draft's
# scripts/genus_synth.tcl (slow_vdd1v0, no scan flops, 200 MHz SDC); the RTL
# file list comes from the folder so the new orientation block is included.
# Paths come from run_flow.csh: FS_RTL_DIR, FS_REPORTS, FS_PDK, FS_BUNDLE.

set rtl_dir $env(FS_RTL_DIR)
set report_dir [file join $env(FS_REPORTS) genus]
set library_file [file join $env(FS_PDK) timing slow_vdd1v0_basicCells.lib]
set sdc_file [file join $env(FS_BUNDLE) server constraints.sdc]
file mkdir $report_dir

set_db init_lib_search_path [list [file dirname $library_file]]
set_db library [list $library_file]
set_db hdl_track_filename_row_col true

set scan_cells [get_db lib_cells *SDFF*]
if {[llength $scan_cells] > 0} {
    set_db $scan_cells .avoid true
}

# Optional experiment: FS_CLOCK_GATING=1 lets Genus insert clock gates for
# the enable-loaded registers (orientation, counters, pipeline holds).
if {[info exists env(FS_CLOCK_GATING)] && $env(FS_CLOCK_GATING) == 1} {
    set_db lp_insert_clock_gating true
    puts "FS_GENUS clock gating enabled"
}

set rtl_files [lsort [glob [file join $rtl_dir *.sv]]]
puts "FS_GENUS rtl_files=$rtl_files"
read_hdl -sv $rtl_files
elaborate dvs_world_mapper_top

check_design -unresolved > [file join $report_dir check_design.rpt]
read_sdc $sdc_file

syn_generic
syn_map
syn_opt

report_area > [file join $report_dir area.rpt]
report_timing -max_paths 30 > [file join $report_dir timing.rpt]
report_power > [file join $report_dir power_vectorless.rpt]
report_qor > [file join $report_dir qor.rpt]
report_gates > [file join $report_dir gates.rpt]
if {[catch {report_design_rules > [file join $report_dir design_rules.rpt]} msg]} {
    puts "FS_WARN report_design_rules: $msg"
}
if {[catch {report_clock_gating > [file join $report_dir clock_gating.rpt]} msg]} {
    puts "FS_WARN report_clock_gating: $msg"
}

# Area and flop count per block.  The design is flattened, so cells are
# grouped by the instance-name prefix that ungrouping leaves behind; cells
# created after ungrouping carry no prefix and stay in "other".
if {[catch {
    set fh [open [file join $report_dir block_area.rpt] w]
    puts $fh [format "%-14s %8s %8s %12s" block cells flops area_um2]
    set seen {}
    foreach prefix {u_decoder u_orientation u_mapper} {
        set cells 0
        set flops 0
        set area 0.0
        foreach inst [get_db insts ${prefix}_*] {
            incr cells
            set area [expr {$area + [get_db $inst .area]}]
            if {[regexp {_reg(\[[0-9]+\])*$} [get_db $inst .base_name]]} { incr flops }
            lappend seen [get_db $inst .name]
        }
        puts $fh [format "%-14s %8d %8d %12.3f" $prefix $cells $flops $area]
    }
    set seen [lsort -unique $seen]
    set cells 0
    set flops 0
    set area 0.0
    foreach inst [get_db insts] {
        if {[lsearch -exact -sorted $seen [get_db $inst .name]] >= 0} { continue }
        incr cells
        set area [expr {$area + [get_db $inst .area]}]
        if {[regexp {_reg(\[[0-9]+\])*$} [get_db $inst .base_name]]} { incr flops }
    }
    puts $fh [format "%-14s %8d %8d %12.3f" other $cells $flops $area]
    close $fh
} msg]} {
    puts "FS_WARN block area report: $msg"
}

write_hdl > [file join $report_dir dvs_world_mapper_top_mapped.v]
write_sdc > [file join $report_dir dvs_world_mapper_top_mapped.sdc]

puts "FS_GENUS_PASS library=$library_file"
exit
