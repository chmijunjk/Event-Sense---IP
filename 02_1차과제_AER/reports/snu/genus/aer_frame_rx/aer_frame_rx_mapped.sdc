# ####################################################################

#  Created by Genus(TM) Synthesis Solution 23.14-s090_1 on Mon Aug 24 11:53:16 KST 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design aer_frame_rx

create_clock -name "clk" -period 10.0 -waveform {0.0 5.0} [get_ports clk]
set_clock_gating_check -setup 0.0 
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports rst]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports in_valid]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_tag[1]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_tag[0]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_data[3]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_data[2]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_data[1]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {in_data[0]}]
set_input_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports out_ready]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports in_ready]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports out_valid]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_row[3]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_row[2]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_row[1]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_row[0]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_col[3]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_col[2]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_col[1]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {out_col[0]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[31]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[30]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[29]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[28]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[27]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[26]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[25]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[24]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[23]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[22]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[21]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[20]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[19]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[18]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[17]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[16]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[15]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[14]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[13]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[12]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[11]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[10]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[9]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[8]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[7]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[6]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[5]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[4]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[3]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[2]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[1]}]
set_output_delay -clock [get_clocks clk] -add_delay 1.0 [get_ports {protocol_error_count[0]}]
set_wire_load_mode "enclosed"
set_clock_uncertainty -setup 0.1 [get_clocks clk]
set_clock_uncertainty -hold 0.1 [get_clocks clk]
