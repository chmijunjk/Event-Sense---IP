clear; clc;

scriptPath = mfilename("fullpath");
simulinkDir = fileparts(scriptPath);
projectRoot = fileparts(simulinkDir);

modelName = "EventSense_Simulink";
modelPath = fullfile(simulinkDir, modelName + ".slx");

if bdIsLoaded(modelName)
    close_system(modelName, 0);
end

if exist(modelPath, "file")
    delete(modelPath);
end

new_system(modelName);
open_system(modelName);

set_param(modelName, "Solver", "FixedStepDiscrete");
set_param(modelName, "FixedStep", "1");
set_param(modelName, "StopTime", "1999");
initCommand = "addpath(fileparts(get_param(bdroot,'FileName'))); sample_in_signal = load_sample_signal();";
set_param(modelName, "InitFcn", initCommand);

% Top-level source.
add_block("simulink/Sources/From Workspace", modelName + "/Sample Source", ...
    "Position", [80 135 210 175], ...
    "VariableName", "sample_in_signal");

% Hardware candidate subsystem.
dutPath = modelName + "/EventSense_DUT";
add_block("built-in/Subsystem", dutPath, ...
    "Position", [300 95 520 240]);

% Clear default subsystem content.
try
    delete_line(char(dutPath), "In1/1", "Out1/1");
catch
end

try
    delete_block(dutPath + "/In1");
catch
end

try
    delete_block(dutPath + "/Out1");
catch
end

add_block("simulink/Ports & Subsystems/In1", dutPath + "/sample_in", ...
    "Position", [45 103 75 117], ...
    "OutDataTypeStr", "uint16");

corePath = dutPath + "/EventSenseCore";
add_block("simulink/User-Defined Functions/MATLAB Function", corePath, ...
    "Position", [145 58 330 172]);

outNames = ["smooth_out", "baseline_out", "corrected_out", "event_flag", "event_value"];
for k = 1:numel(outNames)
    y = 35 + 40 * k;
    add_block("simulink/Ports & Subsystems/Out1", dutPath + "/" + outNames(k), ...
        "Position", [430 y 460 y + 14]);
end

% Write MATLAB Function block code.
rt = sfroot;
chart = rt.find("-isa", "Stateflow.EMChart", "Path", corePath);
chart.Script = strjoin([
    "function [smooth_out, baseline_out, corrected_out, event_flag, event_value] = eventsense_core(sample_in)"
    "%#codegen"
    ""
    "smooth_out = uint16(0);"
    "baseline_out = int32(0);"
    "corrected_out = int32(0);"
    "event_flag = uint8(0);"
    "event_value = int32(0);"
    ""
    "persistent d0 d1 d2 baseline initialized last_event"
    ""
    "if isempty(initialized)"
    "    d0 = uint16(0);"
    "    d1 = uint16(0);"
    "    d2 = uint16(0);"
    "    baseline = int32(0);"
    "    initialized = false;"
    "    last_event = int32(0);"
    "end"
    ""
    "if ~initialized"
    "    d0 = sample_in;"
    "    d1 = sample_in;"
    "    d2 = sample_in;"
    "    smooth_u16 = sample_in;"
    "    baseline = int32(sample_in);"
    "    initialized = true;"
    "    corrected_i32 = int32(0);"
    "else"
    "    sum4 = uint32(sample_in) + uint32(d0) + uint32(d1) + uint32(d2);"
    "    smooth_u16 = uint16(bitsrl(sum4, 2));"
    "    d2 = d1;"
    "    d1 = d0;"
    "    d0 = sample_in;"
    "    diff = int32(smooth_u16) - baseline;"
    "    if abs(diff) <= int32(60)"
    "        baseline = baseline + bitsra(diff, 5);"
    "    end"
    "    corrected_i32 = int32(smooth_u16) - baseline;"
    "end"
    ""
    "delta = corrected_i32 - last_event;"
    ""
    "if abs(delta) >= int32(90)"
    "    event_flag = uint8(1);"
    "    last_event = corrected_i32;"
    "else"
    "    event_flag = uint8(0);"
    "end"
    ""
    "smooth_out = smooth_u16;"
    "baseline_out = baseline;"
    "corrected_out = corrected_i32;"
    "event_value = last_event;"
    "end"
], newline);

% Dummy input for diagram update. Real data is loaded by the model InitFcn.
sample_in_signal = timeseries(uint16(zeros(16, 1)), (0:15)');
assignin("base", "sample_in_signal", sample_in_signal);

add_line(dutPath, "sample_in/1", "EventSenseCore/1", "autorouting", "on");

% Update the diagram so MATLAB Function ports are created.
set_param(modelName, "SimulationCommand", "update");

for k = 1:numel(outNames)
    add_line(dutPath, "EventSenseCore/" + k, outNames(k) + "/1", "autorouting", "on");
end

add_line(modelName, "Sample Source/1", "EventSense_DUT/1", "autorouting", "on");

for k = 1:numel(outNames)
    y = 40 + 65 * k;
    blockPath = modelName + "/" + outNames(k) + " To Workspace";
    add_block("simulink/Sinks/To Workspace", blockPath, ...
        "Position", [650 y 800 y + 30], ...
        "VariableName", outNames(k) + "_simout", ...
        "SaveFormat", "Array");
    add_line(modelName, "EventSense_DUT/" + k, outNames(k) + " To Workspace/1", ...
        "autorouting", "on");
end

save_system(modelName, modelPath);
close_system(modelName, 0);

disp("Created Simulink model:");
disp(modelPath);
