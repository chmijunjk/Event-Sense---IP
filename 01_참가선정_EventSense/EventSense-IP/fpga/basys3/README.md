# Basys 3 Demo Top

This wrapper connects the EventSense RTL IP to Basys 3 board I/O.

- `sw[11:0]`: 12-bit sample input
- `sw[15:14]`: display selector
  - `00`: smoothed sample
  - `01`: baseline
  - `10`: corrected value
  - `11`: event value
- `btnC`: reset (synchronized to `clk` inside the wrapper)
- `led[11:0]`: selected display value lower bits
- `led[12]`: output valid
- `led[13]`: baseline freeze status
- `led[14]`: event pulse held briefly for visibility
- `led[15]`: selected display value sign bit
- 7-segment display: selected 16-bit value in hexadecimal

## Sample Rate

Samples enter the IP at 1 kHz (`SAMPLE_DIV = 100_000` at 100 MHz), matching the
simulated sample rate. Without this divider the EMA baseline would converge in
under a microsecond and baseline tracking would be invisible on the board.
When the Pmod AD1 sensor path is added, its SPI read-complete strobe will
replace `sample_tick` as `in_valid`.
