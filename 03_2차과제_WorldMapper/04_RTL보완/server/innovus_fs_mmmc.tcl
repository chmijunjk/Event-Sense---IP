# MMMC for the revised RTL.  Setup is checked at the slow corner as in the
# draft; hold is also checked at the fast corner (the draft had slow only).
set pdk $env(FS_PDK)
set slow_lib [file join $pdk timing slow_vdd1v0_basicCells.lib]
set sdc_file [file join $env(FS_REPORTS) genus dvs_world_mapper_top_mapped.sdc]
set qrc_file [file join $pdk qrc qx gpdk045.tch]

set fast_lib ""
foreach pattern {fast_vdd1v0_basicCells.lib fast_vdd1v0*.lib fast*basicCells.lib} {
    set found [lsort [glob -nocomplain [file join $pdk timing $pattern]]]
    if {[llength $found] > 0} {
        set fast_lib [lindex $found 0]
        break
    }
}

create_library_set -name slow_lib -timing [list $slow_lib]
create_rc_corner -name rc_typ -qx_tech_file $qrc_file
create_delay_corner -name slow_corner -library_set slow_lib -rc_corner rc_typ
create_constraint_mode -name func_mode -sdc_files [list $sdc_file]
create_analysis_view -name slow_view -constraint_mode func_mode -delay_corner slow_corner

if {$fast_lib ne ""} {
    puts "FS_MMMC fast_lib=$fast_lib"
    create_library_set -name fast_lib -timing [list $fast_lib]
    create_delay_corner -name fast_corner -library_set fast_lib -rc_corner rc_typ
    create_analysis_view -name fast_view -constraint_mode func_mode -delay_corner fast_corner
    set_analysis_view -setup [list slow_view] -hold [list fast_view slow_view]
    set ::fs_hold_view fast_view
} else {
    puts "FS_WARN no fast library under [file join $pdk timing]; hold is checked at slow only"
    set_analysis_view -setup [list slow_view] -hold [list slow_view]
    set ::fs_hold_view slow_view
}
