puts "FS_PNR_SCRIPT v4"
set report_dir [file join $env(FS_REPORTS) innovus]
set pdk $env(FS_PDK)
file mkdir $report_dir
set init_top_cell dvs_world_mapper_top
set init_verilog [file join $env(FS_REPORTS) genus dvs_world_mapper_top_mapped.v]
set init_lef_file [list [file join $pdk lef gsclib045_tech.lef] [file join $pdk lef gsclib045_macro.lef]]
set init_mmmc_file $env(FS_MMMC)
set init_pwr_net VDD
set init_gnd_net VSS
init_design
setDesignMode -process 45
globalNetConnect VDD -type pgpin -pin VDD -inst * -verbose
globalNetConnect VSS -type pgpin -pin VSS -inst * -verbose
floorPlan -r 1.0 0.62 15 15 15 15
set input_pins [get_object_name [get_ports -filter {direction == in}]]
set output_pins [get_object_name [get_ports -filter {direction == out}]]
editPin -pin $input_pins -side LEFT -layer Metal3 -spreadType SIDE
editPin -pin $output_pins -side RIGHT -layer Metal3 -spreadType SIDE
addRing -nets {VDD VSS} -type core_rings -follow core -layer {top Metal5 bottom Metal5 left Metal6 right Metal6} -width 2.0 -spacing 1.0 -offset 1.5
if {[catch {setOptMode -fixFanoutLoad true} fs_msg]} {puts "FS_WARN setOptMode -fixFanoutLoad: $fs_msg"}
if {[catch {setOptMode -holdTargetSlack 0.010} fs_msg]} {puts "FS_WARN setOptMode -holdTargetSlack: $fs_msg"}
setPlaceMode -place_global_cong_effort high
setPlaceMode -place_global_reorder_scan false
place_opt_design
sroute -nets {VDD VSS} -connect {corePin floatingStripe} -layerChangeRange {Metal1 Metal6} -corePinTarget firstAfterRowEnd -allowJogging 1 -crossoverViaLayerRange {Metal1 Metal6}
clock_opt_design
optDesign -postCTS
optDesign -postCTS -hold
routeDesign
routeDesign -wireOpt
setExtractRCMode -engine postRoute -effortLevel medium -coupled true
setAnalysisMode -analysisType onChipVariation -cppr both
optDesign -postRoute
optDesign -postRoute -hold
if {[catch {ecoRoute -fix_drc} fs_msg]} {puts "FS_WARN ecoRoute -fix_drc: $fs_msg"}
extractRC
timeDesign -postRoute -outDir [file join $report_dir timing_setup]
timeDesign -postRoute -hold -outDir [file join $report_dir timing_hold]
report_area > [file join $report_dir area.rpt]
report_power > [file join $report_dir power.rpt]
report_design > [file join $report_dir design.rpt]
verifyConnectivity -type all -report [file join $report_dir connectivity.rpt]
verify_drc -report [file join $report_dir drc.rpt]
saveNetlist [file join $report_dir dvs_world_mapper_top_postroute.v]
set fs_sdf [file join $report_dir dvs_world_mapper_top_postroute.sdf]
set fs_sdf_mode none
if {$fs_sdf_mode eq "none" && [catch {write_sdf -recrem split -min_view $env(FS_MIN_VIEW) -max_view slow_view $fs_sdf} fs_msg] == 0} {set fs_sdf_mode "recrem_split min_view=$env(FS_MIN_VIEW) max_view=slow_view"}
if {$fs_sdf_mode eq "none"} {puts "FS_WARN write_sdf with views: $fs_msg"}
if {$fs_sdf_mode eq "none" && [catch {write_sdf -recrem split $fs_sdf} fs_msg] == 0} {set fs_sdf_mode recrem_split}
if {$fs_sdf_mode eq "none"} {puts "FS_WARN write_sdf -recrem split: $fs_msg"}
if {$fs_sdf_mode eq "none" && [catch {write_sdf $fs_sdf} fs_msg] == 0} {set fs_sdf_mode default}
puts "FS_SDF_MODE $fs_sdf_mode"
rcOut -spef [file join $report_dir dvs_world_mapper_top_postroute.spef]
defOut -floorplan -netlist -routing [file join $report_dir dvs_world_mapper_top.def]
saveDesign [file join $report_dir dvs_world_mapper_top.enc]
streamOut [file join $report_dir dvs_world_mapper_top.gds] -structureName dvs_world_mapper_top -mode ALL -units 1000
puts "FS_INNOVUS_PASS"
exit
