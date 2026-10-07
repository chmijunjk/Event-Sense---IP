create_clock -name core_clk -period 5.000 [get_ports clk]
set_clock_uncertainty 0.100 [get_clocks core_clk]
set_clock_transition 0.080 [get_clocks core_clk]

set_input_delay 0.500 -clock core_clk [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay 0.500 -clock core_clk [all_outputs]
set_input_transition 0.100 [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_load 0.020 [all_outputs]

set_false_path -from [get_ports rst_n]
set_max_fanout 16 [current_design]
