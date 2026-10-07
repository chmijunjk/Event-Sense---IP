set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports innovus]
file mkdir $report_dir

set init_top_cell dvs_world_mapper_top
set init_verilog [file join $project_root reports genus dvs_world_mapper_top_mapped.v]
set init_lef_file [list \
    [file join $project_root pdk gsclib045_all_v4.7 gsclib045 lef gsclib045_tech.lef] \
    [file join $project_root pdk gsclib045_all_v4.7 gsclib045 lef gsclib045_macro.lef]]
set init_mmmc_file [file join $script_dir innovus_mmmc.tcl]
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
addRing -nets {VDD VSS} -type core_rings -follow core \
    -layer {top Metal5 bottom Metal5 left Metal6 right Metal6} \
    -width 2.0 -spacing 1.0 -offset 1.5

setPlaceMode -place_global_cong_effort high
setPlaceMode -place_global_reorder_scan false
place_opt_design

sroute -nets {VDD VSS} \
    -connect {corePin floatingStripe} \
    -layerChangeRange {Metal1 Metal6} \
    -corePinTarget firstAfterRowEnd \
    -allowJogging 1 \
    -crossoverViaLayerRange {Metal1 Metal6}

clock_opt_design
optDesign -postCTS

routeDesign
routeDesign -wireOpt

setExtractRCMode -engine postRoute -effortLevel medium -coupled true
extractRC
setAnalysisMode -analysisType onChipVariation -cppr both

timeDesign -postRoute -outDir [file join $report_dir timing_setup]
timeDesign -postRoute -hold -outDir [file join $report_dir timing_hold]
report_area > [file join $report_dir area.rpt]
report_power > [file join $report_dir power.rpt]
report_design > [file join $report_dir design.rpt]
verifyConnectivity -type all -report [file join $report_dir connectivity.rpt]
verify_drc -report [file join $report_dir drc.rpt]

saveNetlist [file join $report_dir dvs_world_mapper_top_postroute.v]
write_sdf [file join $report_dir dvs_world_mapper_top_postroute.sdf]
rcOut -spef [file join $report_dir dvs_world_mapper_top_postroute.spef]
defOut -floorplan -netlist -routing [file join $report_dir dvs_world_mapper_top.def]
saveDesign [file join $report_dir dvs_world_mapper_top.enc]

streamOut [file join $report_dir dvs_world_mapper_top.gds] \
    -structureName dvs_world_mapper_top \
    -mode ALL \
    -units 1000

if {[llength [info commands saveImage]] > 0} {
    saveImage -file [file join $report_dir layout.png] -area all
}

puts "WORLD_MAPPER_INNOVUS_PASS"
exit
