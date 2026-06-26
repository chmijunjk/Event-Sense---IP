clear; clc;

scriptPath = mfilename("fullpath");
simulinkDir = fileparts(scriptPath);
projectRoot = fileparts(simulinkDir);

modelName = "EventSense_Simulink";
modelPath = fullfile(simulinkDir, modelName + ".slx");
inputPath = fullfile(projectRoot, "data", "synthetic_sensor_data.csv");
outputPath = fullfile(projectRoot, "report", "simulink_run_summary.txt");

if ~exist(modelPath, "file")
    run(fullfile(simulinkDir, "create_eventsense_simulink_model.m"));
end

data = readtable(inputPath);
sampleTime = double(data.sample);
sampleValue = uint16(data.raw);
sample_in_signal = timeseries(sampleValue, sampleTime);

load_system(modelPath);
simOut = sim(modelName, "StopTime", string(sampleTime(end)));

fid = fopen(outputPath, "w");
fprintf(fid, "EventSense-IP Simulink run complete\n");
fprintf(fid, "samples: %d\n", height(data));
fprintf(fid, "model: simulink/EventSense_Simulink.slx\n");
fprintf(fid, "outputs available in simulation output object\n");
fclose(fid);

close_system(modelName, 0);

disp("Simulink run complete.");
disp(outputPath);
