set project_root [file normalize [file join [file dirname [info script]] ..]]
set lib_file [file join $project_root pdk gsclib045_all_v4.7 gsclib045 timing slow_vdd1v0_basicCells.lib]
set sdc_file [file join $project_root reports genus dvs_world_mapper_top_mapped.sdc]
set qrc_file [file join $project_root pdk gsclib045_all_v4.7 gsclib045 qrc qx gpdk045.tch]

create_library_set -name slow_lib -timing [list $lib_file]
create_rc_corner -name rc_typ -qx_tech_file $qrc_file
create_delay_corner -name slow_corner -library_set slow_lib -rc_corner rc_typ
create_constraint_mode -name func_mode -sdc_files [list $sdc_file]
create_analysis_view -name slow_view -constraint_mode func_mode -delay_corner slow_corner
set_analysis_view -setup [list slow_view] -hold [list slow_view]
