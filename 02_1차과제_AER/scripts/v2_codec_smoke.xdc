# Timing target for the Vivado portability smoke test. This is not a substitute
# for the contest Genus/PDK constraint set.
set aer_clock_period_ns 10.0
if {[info exists ::env(AER_CLOCK_NS)] && $::env(AER_CLOCK_NS) ne ""} {
    set aer_clock_period_ns $::env(AER_CLOCK_NS)
}

create_clock -name clk -period $aer_clock_period_ns [get_ports clk]
