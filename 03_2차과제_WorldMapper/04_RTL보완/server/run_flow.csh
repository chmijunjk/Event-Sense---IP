#!/bin/csh -f
# Contest-server flow for a revised RTL folder of this bundle.
#
#   csh server/run_flow.csh [step] [rtl_dir]
#     step     check | rtl | genus | innovus | post | summary | pnr | all (default)
#     rtl_dir  folder of .sv files in this bundle (default rtl)
#
# Copy this bundle (the 04_RTL보완 folder) into the phase-2 project on the
# server, e.g. /home/data/aiasic26410/nexus_aer_2026_phase2/fs_rev; the PDK is
# then found at ../pdk.  Set FS_PDK to use another gsclib045 folder, and
# FS_CLOCK_GATING=1 to let Genus insert clock gates (reports get a _cg suffix).
#
# Steps
#   check    PDK files and tools
#   rtl      Xcelium RTL: directed frame-sync test, and 12 frames of the
#            official roll recording compared bit-exact with the model output
#   genus    synthesis (slow corner, same settings as the draft)
#   innovus  place and route, setup at slow, hold at fast, SDF with split RECREM
#   post     the routed netlist with SDF on the same 12 frames, once with
#            MTM MAXIMUM (slow) and once with MINIMUM (fast)
#   summary  reports/<rtl_dir>/summary.txt with the numbers to send back
#   pnr      innovus, post and summary (to rerun after a finished genus step)

set nonomatch
set script_dir = $0:h
if ("$script_dir" == "$0") set script_dir = .
set bundle = `cd "$script_dir/.." && pwd`
cd "$bundle"

# (block ifs: csh expands a one-line if's command even when it is false)
set step = all
if ($#argv >= 1) then
    set step = "$argv[1]"
endif
set variant = rtl
if ($#argv >= 2) then
    set variant = "$argv[2]"
endif
switch ("$step")
    case check:
    case rtl:
    case genus:
    case innovus:
    case post:
    case summary:
    case pnr:
    case all:
        breaksw
    default:
        echo "usage: csh server/run_flow.csh [check|rtl|genus|innovus|post|summary|pnr|all] [rtl_dir]"
        exit 1
endsw
if (! -d "$bundle/$variant") then
    echo "FS_FLOW_FAIL no RTL folder $bundle/$variant"
    exit 1
endif

if (-f ~/control_digi.cshrc) source ~/control_digi.cshrc

set project = $bundle:h
if (! $?FS_PDK) setenv FS_PDK "$project/pdk/gsclib045_all_v4.7/gsclib045"
set tag = $variant
if ($?FS_CLOCK_GATING) then
    if ("$FS_CLOCK_GATING" == "1") set tag = ${variant}_cg
endif
setenv FS_BUNDLE "$bundle"
setenv FS_RTL_DIR "$bundle/$variant"
setenv FS_REPORTS "$bundle/reports/$tag"
set R = "$FS_REPORTS"
set V = "$bundle/server/vectors"
set rtl_files = ( $FS_RTL_DIR/*.sv )
set slice = "+WORDS=$V/roll12.dvs +CFG=$V/roll12_cfg.hex +CFG_FIRST=1 +CFG_ROWS=12 +STALL=10"
mkdir -p "$R"
echo "FS_FLOW step=$step rtl=$FS_RTL_DIR reports=$R pdk=$FS_PDK"

# ---------------------------------------------------------------- check
if ("$step" == check || "$step" == all) then
    set bad = 0
    foreach f ( $FS_PDK/timing/slow_vdd1v0_basicCells.lib \
                $FS_PDK/lef/gsclib045_tech.lef $FS_PDK/lef/gsclib045_macro.lef \
                $FS_PDK/qrc/qx/gpdk045.tch $FS_PDK/verilog/slow_vdd1v0_basicCells.v \
                $V/roll12.dvs $V/roll12_cfg.hex $V/roll12_expected.hex.gz )
        if (! -f "$f") then
            echo "FS_CHECK missing $f"
            set bad = 1
        endif
    end
    foreach t ( xrun genus innovus gzip cmp md5sum )
        which $t >& /dev/null
        if ($status != 0) then
            echo "FS_CHECK $t not on PATH"
            set bad = 1
        endif
    end
    echo "FS_CHECK fast libraries:"
    ls $FS_PDK/timing | grep -i fast
    echo "FS_CHECK rtl files: $rtl_files"
    if ($bad != 0) then
        echo "FS_FLOW_FAIL step=check"
        exit 1
    endif
    echo "FS_CHECK_PASS"
endif

# ---------------------------------------------------------------- rtl
if ("$step" == rtl || "$step" == all) then
    set d = "$R/rtl_sim"
    mkdir -p "$d"
    rm -rf "$d/xcelium_directed.d" "$d/xcelium_stream.d"
    xrun -64bit -sv -nowarn DLCPTH -timescale 1ns/1ps \
        -xmlibdirname "$d/xcelium_directed.d" -logfile "$d/directed.log" \
        $rtl_files tb/tb_frame_sync.sv
    grep -q FRAME_SYNC_TEST_PASS "$d/directed.log"
    if ($status != 0) then
        echo "FS_FLOW_FAIL step=rtl directed test, see $d/directed.log"
        exit 2
    endif
    xrun -64bit -sv -nowarn DLCPTH -timescale 1ns/1ps \
        -xmlibdirname "$d/xcelium_stream.d" -logfile "$d/stream.log" \
        $rtl_files tb/tb_world_mapper_stream_fs.sv \
        $slice +OUT=$d/roll12.out.hex +APPLIED=$d/roll12_applied.csv
    csh -f server/compare_slice.csh "$d" rtl_stream
    if ($status != 0) then
        echo "FS_FLOW_FAIL step=rtl stream compare, see $d/compare.txt"
        exit 2
    endif
endif

# ---------------------------------------------------------------- genus
if ("$step" == genus || "$step" == all) then
    mkdir -p "$R/genus"
    rm -f "$R/genus"/genus.log* "$R/genus"/genus.cmd*
    genus -batch -files server/genus_fs.tcl -log "$R/genus/genus"
    grep -q FS_GENUS_PASS "$R/genus/genus.log"
    if ($status != 0) then
        echo "FS_FLOW_FAIL step=genus, see $R/genus/genus.log"
        exit 3
    endif
endif

# ---------------------------------------------------------------- innovus
if ("$step" == innovus || "$step" == pnr || "$step" == all) then
    mkdir -p "$R/innovus"
    rm -f "$R/innovus"/innovus.log* "$R/innovus"/innovus.cmd*
    # The MMMC file is written here as plain commands, and the Innovus script
    # is flat (no comments, no multi-line blocks) like the draft's: Innovus
    # rejected an earlier script with blocks as "missing close-brace".
    # Setup at the slow corner; hold also at the fast corner when gsclib045
    # has one.
    set fast = ""
    foreach f ( $FS_PDK/timing/fast_vdd1v0_basicCells.lib $FS_PDK/timing/fast_vdd1v2_basicCells.lib )
        if ("$fast" == "") then
            if (-f "$f") set fast = "$f"
        endif
    end
    set mmmc = "$R/innovus/mmmc.tcl"
    echo "create_library_set -name slow_lib -timing [list $FS_PDK/timing/slow_vdd1v0_basicCells.lib]" > "$mmmc"
    echo "create_rc_corner -name rc_typ -qx_tech_file $FS_PDK/qrc/qx/gpdk045.tch" >> "$mmmc"
    echo "create_delay_corner -name slow_corner -library_set slow_lib -rc_corner rc_typ" >> "$mmmc"
    echo "create_constraint_mode -name func_mode -sdc_files [list $R/genus/dvs_world_mapper_top_mapped.sdc]" >> "$mmmc"
    echo "create_analysis_view -name slow_view -constraint_mode func_mode -delay_corner slow_corner" >> "$mmmc"
    if ("$fast" != "") then
        echo "create_library_set -name fast_lib -timing [list $fast]" >> "$mmmc"
        echo "create_delay_corner -name fast_corner -library_set fast_lib -rc_corner rc_typ" >> "$mmmc"
        echo "create_analysis_view -name fast_view -constraint_mode func_mode -delay_corner fast_corner" >> "$mmmc"
        echo "set_analysis_view -setup [list slow_view] -hold [list fast_view slow_view]" >> "$mmmc"
        setenv FS_MIN_VIEW fast_view
    else
        echo "set_analysis_view -setup [list slow_view] -hold [list slow_view]" >> "$mmmc"
        setenv FS_MIN_VIEW slow_view
    endif
    setenv FS_MMMC "$mmmc"
    echo "FS_MMMC fast_lib=$fast min_view=$FS_MIN_VIEW" > "$R/innovus/fs_mmmc.txt"
    cat "$R/innovus/fs_mmmc.txt"
    # Tcl puts output reaches stdout but not innovus.log, so keep stdout too.
    innovus -no_gui -batch -files server/innovus_fs_pnr.tcl -log "$R/innovus/innovus" |& tee "$R/innovus/innovus_stdout.log"
    grep -q FS_INNOVUS_PASS "$R/innovus/innovus_stdout.log"
    if ($status != 0) then
        echo "FS_FLOW_FAIL step=innovus, see $R/innovus/innovus.log"
        exit 4
    endif
endif

# ---------------------------------------------------------------- post
set post_fail = 0
if ("$step" == post || "$step" == pnr || "$step" == all) then
    set netlist = "$R/innovus/dvs_world_mapper_top_postroute.v"
    set sdf = "$R/innovus/dvs_world_mapper_top_postroute.sdf"
    set cells = "$FS_PDK/verilog/slow_vdd1v0_basicCells.v"
    rm -f "$sdf.X"
    foreach corner ( slow fast )
        if ("$corner" == slow) set mtm = MAXIMUM
        if ("$corner" == fast) set mtm = MINIMUM
        set d = "$R/postsim_$corner"
        mkdir -p "$d"
        rm -rf "$d/xcelium.d"
        printf 'COMPILED_SDF_FILE = "%s",\nSCOPE = tb_world_mapper_stream_fs.dut,\nMTM_CONTROL = "%s",\nSCALE_FACTORS = "1.0:1.0:1.0",\nSCALE_TYPE = "FROM_MTM";\n' "$sdf.X" "$mtm" > "$d/sdf.cmd"
        xrun -64bit -sv -nowarn DLCPTH -timescale 1ns/1ps \
            -xmlibdirname "$d/xcelium.d" -logfile "$d/xrun.log" \
            +neg_tchk -sdf_cmd_file "$d/sdf.cmd" -top tb_world_mapper_stream_fs \
            "$cells" "$netlist" tb/tb_world_mapper_stream_fs.sv \
            $slice +OUT=$d/roll12.out.hex +APPLIED=$d/roll12_applied.csv
        csh -f server/compare_slice.csh "$d" "postsim_$corner"
        if ($status != 0) then
            echo "FS_FLOW_FAIL step=post corner=$corner, see $d/compare.txt and $d/xrun.log"
            set post_fail = 1
        endif
    end
endif

# ---------------------------------------------------------------- summary
if ("$step" == summary || "$step" == all || "$step" == post || "$step" == pnr) then
    csh -f server/summary.csh "$R" "$tag"
    echo "FS_FLOW_DONE summary=$R/summary.txt"
endif
if ($post_fail != 0) exit 5
exit 0
