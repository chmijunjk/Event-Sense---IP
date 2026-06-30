# Verilog Self-Check Summary

Status: PASS

The hand-written Verilog RTL was simulated with Vivado xsim and compared against
Python golden vectors exported from `data/synthetic_sensor_data.csv`.

## Flow

1. `sim/export_rtl_expected.py` exported `data/rtl_expected_vectors.txt`.
2. `tb/tb_eventsense_selfcheck.v` drove the 2000 raw samples into `eventsense_top`.
3. The testbench compared these RTL outputs against the Python golden model:
   - `smooth_out`
   - `baseline_out`
   - `corrected_out`
   - `event_flag`
   - `event_value`
4. Any mismatch calls `$fatal`; a clean run prints `PASS`.

## Result

Run command:

```powershell
cmd /c vivado\run_selfcheck_xsim.bat
```


```text
Loaded 2000 RTL self-check vectors
PASS: EventSense RTL matched Python golden model for 2000 samples
```

## Fix Found By This Check

The first self-check run exposed that `eventsense_top` exported intermediate stage
signals without pipeline alignment. `smooth_out`, `baseline_out`, `corrected_out`,
and `event_flag/event_value` did not refer to the same sample when `out_valid` was
asserted.

`eventsense_top.v` now registers the intermediate outputs so that all top-level
outputs are aligned to `out_valid`.


