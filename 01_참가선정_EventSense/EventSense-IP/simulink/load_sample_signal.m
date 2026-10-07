function sample_in_signal = load_sample_signal()
%LOAD_SAMPLE_SIGNAL Load EventSense sample input for Simulink.

scriptPath = mfilename("fullpath");
simulinkDir = fileparts(scriptPath);
projectRoot = fileparts(simulinkDir);
inputPath = fullfile(projectRoot, "data", "synthetic_sensor_data.csv");

data = readtable(inputPath);
sampleTime = double(data.sample);
sampleValue = uint16(data.raw);
sample_in_signal = timeseries(sampleValue, sampleTime);

assignin("base", "sample_in_signal", sample_in_signal);

end

