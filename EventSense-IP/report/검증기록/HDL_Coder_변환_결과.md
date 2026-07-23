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

This confirms that the Simulink hardware candidate block can be translated into Verilog. (2026-07-19 업데이트: 재생성본 기준 Vivado 합성까지 0 error로 통과함을 확인했다.)

## Verification Result (2026-07-19)

The generated Verilog files were verified in Vivado:

```text
EventSense_DUT.v
EventSenseCore.v
```

- Regenerated output matches the stored copy except for generation timestamp/path comments.
- Vivado synthesis of the regenerated files completed with 0 errors.
- The submitted design uses the hand-written RTL (`rtl/`); the HDL Coder path serves as an independent proof of hardware translatability.
