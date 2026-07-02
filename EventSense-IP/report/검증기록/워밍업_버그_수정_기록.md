# RTL Warm-Up Fix

## Problem

The first RTL version reset the moving-average delay registers to zero.

That made the first smoothed value approximately:

```text
first_smooth = first_raw / 4
```

For a first sensor value near 900, the first smoothed value became about 225. The baseline tracker then initialized the baseline to this wrong value. After that, the difference between the real smoothed value and baseline exceeded the freeze threshold, so the baseline could stay frozen at the wrong value.

## Fix

The moving-average block now seeds its delay registers with the first valid sample.

```text
first raw = 909
d0 = 909
d1 = 909
d2 = 909
smooth = 909
baseline = 909
```

The same fix was applied to:

- manual RTL: `rtl/moving_average.v`
- Simulink model generation script: `simulink/create_eventsense_simulink_model.m`
- HDL Coder generated Verilog: `hdl_codegen/hdlsrc/EventSense_Simulink/EventSenseCore.v`

## Verification

The Python RTL warm-up verifier compares the RTL behavior against the Python reference model over the full synthetic dataset.

Command:

```powershell
python sim/verify_rtl_warmup.py
```

Result:

```text
RTL warm-up verification passed.
checked_samples=2000
initial_baseline=909
event_count=57
```

HDL Coder was also rerun after the fix. The generated HDL check completed with:

```text
0 errors, 0 warnings
```

