# Innovus place and route of the revised RTL.  The draft's
# scripts/innovus_pnr.tcl with these changes:
#   - hold fixed and checked at the fast corner (innovus_fs_mmmc.tcl)
#   - max fanout fixing on, post-route setup and hold optimization added
#   - SDF written with min = fast view, typ/max = slow view and RECOVERY /
#     REMOVAL split, so Xcelium can annotate every timing check (the draft's
#     SDF had an empty typ field and merged RECREM: 0 of 3,947 checks applied)
set report_dir [file join $env(FS_REPORTS) innovus]
set pdk $env(FS_PDK)
file mkdir $report_dir

set init_top_cell dvs_world_mapper_top
set init_verilog [file join $env(FS_REPORTS) genus dvs_world_mapper_top_mapped.v]
set init_lef_file [list \
    [file join $pdk lef gsclib045_tech.lef] \
    [file join $pdk lef gsclib045_macro.lef]]
set init_mmmc_file [file join $env(FS_BUNDLE) server innovus_fs_mmmc.tcl]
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

if {[catch {setOptMode -fixFanoutLoad true} msg]} {
    puts "FS_WARN setOptMode -fixFanoutLoad: $msg"
}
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
optDesign -postCTS -hold

routeDesign
routeDesign -wireOpt

setExtractRCMode -engine postRoute -effortLevel medium -coupled true
setAnalysisMode -analysisType onChipVariation -cppr both
optDesign -postRoute
optDesign -postRoute -hold
extractRC

timeDesign -postRoute -outDir [file join $report_dir timing_setup]
timeDesign -postRoute -hold -outDir [file join $report_dir timing_hold]
if {[catch {report_timing -max_paths 10 > [file join $report_dir timing_setup.rpt]} msg]} {
    puts "FS_WARN report_timing setup: $msg"
}
if {[catch {report_timing -early -max_paths 10 > [file join $report_dir timing_hold.rpt]} msg]} {
    puts "FS_WARN report_timing hold: $msg"
}
report_area > [file join $report_dir area.rpt]
report_power > [file join $report_dir power.rpt]
report_design > [file join $report_dir design.rpt]
verifyConnectivity -type all -report [file join $report_dir connectivity.rpt]
verify_drc -report [file join $report_dir drc.rpt]

saveNetlist [file join $report_dir dvs_world_mapper_top_postroute.v]

# Plain Tcl only here: Innovus' script reader stopped on "missing close-brace"
# for an argument-expansion version of this block.
set ::fs_sdf [file join $report_dir dvs_world_mapper_top_postroute.sdf]
set ::fs_sdf_done 0
proc fs_try_sdf {label args} {
    if {$::fs_sdf_done} {
        return
    }
    if {[catch {eval write_sdf $args [list $::fs_sdf]} msg]} {
        puts "FS_WARN write_sdf $label: $msg"
    } else {
        puts "FS_SDF_MODE $label"
        set ::fs_sdf_done 1
    }
}
if {$::fs_hold_view eq "fast_view"} {
    fs_try_sdf min_fast_typ_slow_max_slow -recrem split -min_view fast_view -typ_view slow_view -max_view slow_view
    fs_try_sdf min_fast_max_slow -recrem split -min_view fast_view -max_view slow_view
}
fs_try_sdf slow_view -recrem split -view slow_view
fs_try_sdf recrem_split -recrem split
fs_try_sdf default
if {!$::fs_sdf_done} {
    puts "FS_ERROR write_sdf failed"
}

rcOut -spef [file join $report_dir dvs_world_mapper_top_postroute.spef]
defOut -floorplan -netlist -routing [file join $report_dir dvs_world_mapper_top.def]
saveDesign [file join $report_dir dvs_world_mapper_top.enc]

streamOut [file join $report_dir dvs_world_mapper_top.gds] \
    -structureName dvs_world_mapper_top \
    -mode ALL \
    -units 1000

if {$::fs_sdf_done} {
    puts "FS_INNOVUS_PASS"
}
exit
