# Shared smoke-test constraint for the standalone V2 TX and RX blocks.
# Contest PPA baseline: 100 MHz target, 1 ns external input/output budget.
create_clock -name clk -period 10.0 [get_ports clk]
set_clock_uncertainty 0.1 [get_clocks clk]

set data_inputs [remove_from_collection [all_inputs] [get_ports clk]]
set_input_delay 1.0 -clock [get_clocks clk] $data_inputs
set_output_delay 1.0 -clock [get_clocks clk] [all_outputs]
