set_clock_latency -source -early -max -rise  -0.0968016 [get_ports {clk}] -clock core_clk 
set_clock_latency -source -early -max -fall  -0.0972344 [get_ports {clk}] -clock core_clk 
set_clock_latency -source -late -max -rise  -0.0968016 [get_ports {clk}] -clock core_clk 
set_clock_latency -source -late -max -fall  -0.0972344 [get_ports {clk}] -clock core_clk 
