# Simulink Step

This folder contains the first Simulink version of EventSense-IP.

## Goal

Create a Simulink model that contains one hardware candidate subsystem:

```text
EventSense_DUT
```

`EventSense_DUT` receives one 12-bit sensor sample and outputs:

- smooth_out
- baseline_out
- corrected_out
- event_flag
- event_value

## Create The Model

Run this from the repository root:

```powershell
& "C:\Program Files\MATLAB\R2026a\bin\matlab.exe" -batch "run('EventSense-IP/simulink/create_eventsense_simulink_model.m')"
```

The script creates:

```text
simulink/EventSense_Simulink.slx
```

## What To Open

Open this file in MATLAB/Simulink:

```text
EventSense-IP/simulink/EventSense_Simulink.slx
```

Then double-click:

```text
EventSense_DUT
```

That subsystem is the part we will later send to HDL Coder.

