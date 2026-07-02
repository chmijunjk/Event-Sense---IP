# HDL Coder Result

## Status

HDL Coder successfully generated Verilog from:

```text
EventSense_Simulink/EventSense_DUT
```

The current HDL generation was rerun after fixing the moving-average warm-up initialization issue. HDL Coder completed with 0 errors and 0 warnings.

## Generated Files

```text
hdl_codegen/hdlsrc/EventSense_Simulink/EventSense_DUT.v
hdl_codegen/hdlsrc/EventSense_Simulink/EventSenseCore.v
```

## Meaning

This confirms that the Simulink hardware candidate block can be translated into Verilog. The next step is Vivado simulation/synthesis.

## Next Step

Use the generated Verilog files in Vivado:

```text
EventSense_DUT.v
EventSenseCore.v
```

Then run:

1. RTL simulation
2. Synthesis
3. Implementation
4. Bitstream generation for Basys 3
