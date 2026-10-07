clear; clc;

scriptPath = mfilename("fullpath");
hdlDir = fileparts(scriptPath);
projectRoot = fileparts(hdlDir);
simulinkDir = fullfile(projectRoot, "simulink");
modelPath = fullfile(simulinkDir, "EventSense_Simulink.slx");
hdlOutputDir = fullfile(hdlDir, "hdlsrc");

addpath(simulinkDir);
load_sample_signal();

if bdIsLoaded("EventSense_Simulink")
    close_system("EventSense_Simulink", 0);
end

load_system(modelPath);

if ~exist(hdlOutputDir, "dir")
    mkdir(hdlOutputDir);
end

hdlset_param("EventSense_Simulink", "TargetLanguage", "Verilog");
hdlset_param("EventSense_Simulink", "TargetDirectory", hdlOutputDir);
hdlset_param("EventSense_Simulink", "HDLSubsystem", "EventSense_Simulink/EventSense_DUT");

makehdl("EventSense_Simulink/EventSense_DUT");

close_system("EventSense_Simulink", 0);

disp("HDL generation complete.");
disp(hdlOutputDir);

