clear; clc;

scriptPath = mfilename("fullpath");
simulinkDir = fileparts(scriptPath);

modelName = "EventSense_RTL_System_Architecture";
modelPath = fullfile(simulinkDir, modelName + ".slx");
previewPath = fullfile(simulinkDir, modelName + ".png");

if bdIsLoaded(modelName)
    close_system(modelName, 0);
end

if exist(modelPath, "file")
    delete(modelPath);
end

new_system(modelName);
open_system(modelName);

set_param(modelName, ...
    "Solver", "FixedStepDiscrete", ...
    "FixedStep", "1e-3", ...
    "StopTime", "1", ...
    "ScreenColor", "white", ...
    "Location", [80 60 1680 960]);

% Report-oriented architecture view. The blocks are masked subsystems so the
% top level stays compact while each hierarchy can still be opened.
corePath = modelName + "/eventsense_top (common core)";
add_block("built-in/Subsystem", corePath, ...
    "Position", [300 80 1320 275], ...
    "BackgroundColor", "orange", ...
    "ForegroundColor", "black", ...
    "ShowName", "off", ...
    "DropShadow", "on");
buildCoreSubsystem(corePath);
applyMask(corePath, [
    "eventsense_top  |  reusable RTL core"
    "sample_in[11:0] + in_valid"
    "moving_average  ->  baseline_tracker  ->  event_detector  ->  output alignment"
    "outputs every valid sample: smooth, baseline, corrected, freeze, event_flag, event_value"
    "SAMPLE_WIDTH=12   BASELINE_SHIFT=5   FREEZE_TH=60   EVENT_TH=90"
]);

switchPath = modelName + "/eventsense_basys3_top";
add_block("built-in/Subsystem", switchPath, ...
    "Position", [80 430 510 795], ...
    "BackgroundColor", "lightBlue", ...
    "ForegroundColor", "black", ...
    "ShowName", "off", ...
    "DropShadow", "on");
buildSwitchWrapper(switchPath);
applyMask(switchPath, [
    "eventsense_basys3_top"
    "SW[11:0] sensor emulation"
    "eventsense_top instance"
    "LED + 7-segment observation"
    "switch demo wrapper"
]);

sensorPath = modelName + "/eventsense_ad1_top";
add_block("built-in/Subsystem", sensorPath, ...
    "Position", [585 430 1015 795], ...
    "BackgroundColor", "lightBlue", ...
    "ForegroundColor", "black", ...
    "ShowName", "off", ...
    "DropShadow", "on");
buildSensorEventWrapper(sensorPath);
applyMask(sensorPath, [
    "eventsense_ad1_top"
    "FSR divider + Pmod AD1"
    "pmod_ad1_spi -> eventsense_top"
    "event_uart_streamer -> PC"
    "event-only 3-byte packet"
]);

characterizationPath = modelName + "/eventsense_ad1_characterization_top";
add_block("built-in/Subsystem", characterizationPath, ...
    "Position", [1090 430 1520 795], ...
    "BackgroundColor", "lightBlue", ...
    "ForegroundColor", "black", ...
    "ShowName", "off", ...
    "DropShadow", "on");
buildCharacterizationWrapper(characterizationPath);
applyMask(characterizationPath, [
    "eventsense_ad1_characterization_top"
    "Pmod AD1 raw ADC + common core"
    "characterization_uart_streamer"
    "all 1 kHz samples, 9-byte packet"
    "load calibration + drift measurement"
]);

addAnnotation(modelName, [300 20 1320 55], ...
    "EventSense-IP 전체 RTL 회로 및 실측 시스템 구성도", 18, true);
addAnnotation(modelName, [540 300 1080 340], ...
    "용도별 최상위 래퍼 3종이 동일한 공통 RTL 코어를 인스턴스화", 12, false);
addAnnotation(modelName, [600 365 1000 400], ...
    "Basys 3 시스템 클럭 100 MHz   |   센서 처리 sample_tick 1 kHz", 11, false);

% Conceptual instantiation arrows are annotations rather than signal lines.
instanceLabel = "공통 코어 인스턴스" + newline + "↓";
addAnnotation(modelName, [255 340 450 405], instanceLabel, 11, false);
addAnnotation(modelName, [700 340 895 405], instanceLabel, 11, false);
addAnnotation(modelName, [1190 340 1385 405], instanceLabel, 11, false);

addAnnotation(modelName, [95 815 500 855], ...
    "디지털 데모: 스위치 → 공통 코어 → 보드 표시부", 10, false);
addAnnotation(modelName, [600 815 1000 855], ...
    "실센서 이벤트 경로: FSR → ADC → 공통 코어 → 이벤트 UART", 10, false);
addAnnotation(modelName, [1100 815 1510 855], ...
    "정량 측정 경로: 전 샘플 + sample index → UART", 10, false);

set_param(modelName, "ZoomFactor", "FitSystem");
save_system(modelName, modelPath);

% Export a ready-to-use preview while keeping the editable SLX as the source.
try
    print("-s" + modelName, "-dpng", "-r180", previewPath);
catch previewError
    warning("Preview export failed: %s", previewError.message);
end

close_system(modelName, 0);

disp("Created report architecture model:");
disp(modelPath);
disp("Created preview:");
disp(previewPath);


function buildCoreSubsystem(systemPath)
clearDefaultSubsystem(systemPath);

add_block("simulink/Ports & Subsystems/In1", systemPath + "/sample_in", ...
    "Position", [30 83 60 97], "OutDataTypeStr", "uint16");

addMaskedStage(systemPath + "/moving_average", [105 55 275 125], ...
    ["moving_average", "4-sample moving average", "add + shift-right 2"]);
addMaskedStage(systemPath + "/baseline_tracker", [330 55 525 125], ...
    ["baseline_tracker", "freeze-EMA baseline", "freeze when |difference| > 60"]);
addMaskedStage(systemPath + "/event_detector", [580 55 750 125], ...
    ["event_detector", "delta event", "event when |delta| >= 90"]);
addMaskedStage(systemPath + "/output_alignment", [805 55 995 125], ...
    ["output alignment", "out_valid aligned", "same-sample pipeline outputs"]);

add_block("simulink/Ports & Subsystems/Out1", systemPath + "/processed_outputs", ...
    "Position", [1045 83 1075 97]);

add_line(systemPath, "sample_in/1", "moving_average/1", "autorouting", "on");
add_line(systemPath, "moving_average/1", "baseline_tracker/1", "autorouting", "on");
add_line(systemPath, "baseline_tracker/1", "event_detector/1", "autorouting", "on");
add_line(systemPath, "event_detector/1", "output_alignment/1", "autorouting", "on");
add_line(systemPath, "output_alignment/1", "processed_outputs/1", "autorouting", "on");
end


function buildSwitchWrapper(systemPath)
clearDefaultSubsystem(systemPath);

add_block("simulink/Ports & Subsystems/In1", systemPath + "/SW_11_0", ...
    "Position", [30 73 60 87], "OutDataTypeStr", "uint16");
addMaskedStage(systemPath + "/1_kHz_sample_enable", [100 45 285 115], ...
    ["1 kHz sample enable", "SAMPLE_DIV = 100000", "btnC reset"]);
addMaskedStage(systemPath + "/eventsense_top_instance", [345 45 555 115], ...
    ["eventsense_top", "common core instance", "switch sample input"]);
addMaskedStage(systemPath + "/display_logic", [615 45 800 115], ...
    ["display logic", "LED event/freeze", "7-segment value"]);
add_block("simulink/Ports & Subsystems/Out1", systemPath + "/LED_7seg", ...
    "Position", [850 73 880 87]);

add_line(systemPath, "SW_11_0/1", "1_kHz_sample_enable/1", "autorouting", "on");
add_line(systemPath, "1_kHz_sample_enable/1", "eventsense_top_instance/1", "autorouting", "on");
add_line(systemPath, "eventsense_top_instance/1", "display_logic/1", "autorouting", "on");
add_line(systemPath, "display_logic/1", "LED_7seg/1", "autorouting", "on");
end


function buildSensorEventWrapper(systemPath)
clearDefaultSubsystem(systemPath);

add_block("simulink/Ports & Subsystems/In1", systemPath + "/AD1_DOUT", ...
    "Position", [25 83 55 97]);
addMaskedStage(systemPath + "/pmod_ad1_spi", [95 55 255 125], ...
    ["pmod_ad1_spi", "AD7476A SPI master", "raw ADC[11:0]"]);
addMaskedStage(systemPath + "/eventsense_top_instance", [310 55 505 125], ...
    ["eventsense_top", "common core instance", "event_flag + event_value"]);
addMaskedStage(systemPath + "/event_uart_streamer", [560 55 770 125], ...
    ["event_uart_streamer", "event samples only", "3-byte packet @ 115200"]);
add_block("simulink/Ports & Subsystems/Out1", systemPath + "/UART_TX", ...
    "Position", [820 83 850 97]);

add_line(systemPath, "AD1_DOUT/1", "pmod_ad1_spi/1", "autorouting", "on");
add_line(systemPath, "pmod_ad1_spi/1", "eventsense_top_instance/1", "autorouting", "on");
add_line(systemPath, "eventsense_top_instance/1", "event_uart_streamer/1", "autorouting", "on");
add_line(systemPath, "event_uart_streamer/1", "UART_TX/1", "autorouting", "on");
end


function buildCharacterizationWrapper(systemPath)
clearDefaultSubsystem(systemPath);

add_block("simulink/Ports & Subsystems/In1", systemPath + "/AD1_DOUT", ...
    "Position", [25 83 55 97]);
addMaskedStage(systemPath + "/pmod_ad1_spi", [95 55 255 125], ...
    ["pmod_ad1_spi", "AD7476A SPI master", "raw ADC[11:0]"]);
addMaskedStage(systemPath + "/eventsense_top_instance", [310 55 505 125], ...
    ["eventsense_top", "common core instance", "corrected + flags"]);
addMaskedStage(systemPath + "/characterization_uart_streamer", [560 45 805 135], ...
    ["characterization_uart_streamer", "sample index + raw ADC", "corrected + freeze + event", "9-byte packet @ 115200"]);
add_block("simulink/Ports & Subsystems/Out1", systemPath + "/UART_TX", ...
    "Position", [855 83 885 97]);

add_line(systemPath, "AD1_DOUT/1", "pmod_ad1_spi/1", "autorouting", "on");
add_line(systemPath, "pmod_ad1_spi/1", "eventsense_top_instance/1", "autorouting", "on");
add_line(systemPath, "eventsense_top_instance/1", "characterization_uart_streamer/1", "autorouting", "on");
add_line(systemPath, "characterization_uart_streamer/1", "UART_TX/1", "autorouting", "on");
end


function addMaskedStage(blockPath, position, labelLines)
add_block("built-in/Subsystem", blockPath, ...
    "Position", position, ...
    "BackgroundColor", "white", ...
    "ForegroundColor", "black", ...
    "ShowName", "off", ...
    "DropShadow", "on");
clearDefaultSubsystem(blockPath);
add_block("simulink/Ports & Subsystems/In1", blockPath + "/in", ...
    "Position", [30 43 60 57]);
add_block("simulink/Ports & Subsystems/Out1", blockPath + "/out", ...
    "Position", [140 43 170 57]);
add_line(blockPath, "in/1", "out/1");
applyMask(blockPath, labelLines);
end


function clearDefaultSubsystem(systemPath)
try
    delete_line(systemPath, "In1/1", "Out1/1");
catch
end
try
    delete_block(systemPath + "/In1");
catch
end
try
    delete_block(systemPath + "/Out1");
catch
end
end


function applyMask(blockPath, labelLines)
existingMask = Simulink.Mask.get(blockPath);
if isempty(existingMask)
    mask = Simulink.Mask.create(blockPath);
else
    mask = existingMask;
end

escaped = replace(string(labelLines), "'", "''");
maskText = join(escaped, "\n");
mask.Display = "disp('" + maskText + "');";
mask.IconFrame = "on";
mask.IconOpaque = "opaque";
end


function addAnnotation(modelName, position, textValue, fontSize, isBold)
annotation = Simulink.Annotation(modelName, textValue);
% Simulink.Annotation uses [left top width height], while the calls above use
% the same [left top right bottom] convention as block Position values.
annotation.Position = [position(1), position(2), ...
    position(3) - position(1), position(4) - position(2)];
annotation.FontSize = fontSize;
annotation.HorizontalAlignment = "center";
if isBold
    annotation.FontWeight = "bold";
end
annotation.BackgroundColor = "white";
annotation.DropShadow = false;
end
