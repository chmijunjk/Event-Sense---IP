set script_dir [file dirname [file normalize [info script]]]
set project_root [file dirname $script_dir]
set report_dir [file join $project_root reports innovus]

restoreDesign [file join $report_dir dvs_world_mapper_top.enc.dat] dvs_world_mapper_top

puts "PICTURE_COMMANDS=[info commands *picture*] [info commands *Image*] [info commands *GIF*]"
puts "VIEW_COMMANDS=[info commands *fit*] [info commands *zoom*] [info commands *DrawView*] [info commands win]"

if {[llength [info commands win]] > 0} { win }
if {[llength [info commands setDrawView]] > 0} { setDrawView place }
if {[llength [info commands fit]] > 0} { fit }
if {[llength [info commands redraw]] > 0} { redraw }

if {[llength [info commands gui_dump_picture]] > 0} {
    gui_dump_picture [file join $report_dir layout.png] \
        -format PNG -width 1600 -height 1200
} elseif {[llength [info commands gui_write_picture]] > 0} {
    gui_write_picture -file [file join $report_dir layout.png] -format png
} elseif {[llength [info commands dumpToGIF]] > 0} {
    dumpToGIF [file join $report_dir layout.gif]
} elseif {[llength [info commands saveImage]] > 0} {
    saveImage -file [file join $report_dir layout.png] -area all
} else {
    puts "ERROR: No layout image command found"
    exit 2
}

puts "WORLD_MAPPER_LAYOUT_RENDER_PASS"
exit
