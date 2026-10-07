# HDL Code Generation

This folder is for generating Verilog from the Simulink subsystem:

```text
EventSense_Simulink/EventSense_DUT
```

## Run

```powershell
& "C:\Program Files\MATLAB\R2026a\bin\matlab.exe" -batch "run('EventSense-IP/hdl_codegen/generate_hdl_from_simulink.m')"
```

Expected output:

```text
hdl_codegen/hdlsrc/
```

