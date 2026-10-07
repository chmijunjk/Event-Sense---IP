# ####################################################################

#  Created by Genus(TM) Synthesis Solution 23.14-s090_1 on Mon Aug 24 11:52:48 KST 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design aer_frame_tx

create_clock -name "clk" -period 10.0 -waveform {0.0 5.0} [get_ports clk]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports rst]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports in_valid]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_row[3]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_row[2]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_row[1]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_row[0]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[15]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[14]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[13]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[12]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[11]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[10]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[9]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[8]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[7]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[6]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[5]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[4]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[3]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[2]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[1]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_col_mask[0]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports out_ready]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports in_ready]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports out_valid]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_tag[1]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_tag[0]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_data[3]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_data[2]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_data[1]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_data[0]}]
set_wire_load_mode "enclosed"
set_clock_uncertainty -setup 0.1 [get_clocks clk]
set_clock_uncertainty -hold 0.1 [get_clocks clk]
