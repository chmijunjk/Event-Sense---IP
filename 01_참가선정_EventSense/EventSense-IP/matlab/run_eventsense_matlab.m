clear; clc;

scriptPath = mfilename("fullpath");
matlabDir = fileparts(scriptPath);
projectRoot = fileparts(matlabDir);

inputPath = fullfile(projectRoot, "data", "synthetic_sensor_data.csv");
outputPath = fullfile(projectRoot, "data", "processed_sensor_data_matlab.csv");
metricsPath = fullfile(projectRoot, "report", "performance_metrics_matlab.txt");
figurePath = fullfile(projectRoot, "report", "matlab_result_graphs.png");

data = readtable(inputPath);

raw = double(data.raw);
truePressure = double(data.true_pressure);
idealBaseline = double(data.ideal_baseline);
sample = double(data.sample);
n = height(data);

window = 4;
baselineShift = 5;
freezeThreshold = 60;
eventThreshold = 90;

smooth = zeros(n, 1);
baselineEst = zeros(n, 1);
corrected = zeros(n, 1);
eventFlag = zeros(n, 1);
eventValue = zeros(n, 1);

delayLine = raw(1) * ones(window, 1);
baseline = raw(1);
lastEventValue = 0;

for i = 1:n
    delayLine = [raw(i); delayLine(1:end-1)];
    smooth(i) = floor(sum(delayLine) / window);

    diffBeforeUpdate = smooth(i) - baseline;
    freezeBaseline = abs(diffBeforeUpdate) > freezeThreshold;

    if ~freezeBaseline
        baseline = baseline + floor(diffBeforeUpdate / 2^baselineShift);
    end

    baselineEst(i) = baseline;
    corrected(i) = smooth(i) - baseline;

    if abs(corrected(i) - lastEventValue) >= eventThreshold
        eventFlag(i) = 1;
        lastEventValue = corrected(i);
    end

    eventValue(i) = lastEventValue;
end

result = data;
result.smooth = smooth;
result.baseline_est = baselineEst;
result.corrected = corrected;
result.event_flag = eventFlag;
result.event_value = eventValue;
writetable(result, outputPath);

initialBaseline = raw(1);
rawPressure = raw - initialBaseline;
rawError = rawPressure - truePressure;
correctedError = corrected - truePressure;

rawRmse = sqrt(mean(rawError .^ 2));
correctedRmse = sqrt(mean(correctedError .^ 2));
rmseReduction = 100 * (1 - correctedRmse / rawRmse);

zeroMask = truePressure == 0;
rawZero = rawPressure(zeroMask);
correctedZero = corrected(zeroMask);
rawNoiseVar = var(rawZero, 1);
correctedNoiseVar = var(correctedZero, 1);
noiseVarReduction = 100 * (1 - correctedNoiseVar / rawNoiseVar);

eventCount = sum(eventFlag);
compressionRatio = 100 * (1 - eventCount / n);
baselineMeanAbsError = mean(abs(baselineEst - idealBaseline));

fid = fopen(metricsPath, "w");
fprintf(fid, "EventSense-IP MATLAB result\n");
fprintf(fid, "samples: %d\n", n);
fprintf(fid, "event_count: %d\n", eventCount);
fprintf(fid, "event_compression_ratio_percent: %.3f\n", compressionRatio);
fprintf(fid, "raw_rmse: %.3f\n", rawRmse);
fprintf(fid, "corrected_rmse: %.3f\n", correctedRmse);
fprintf(fid, "rmse_reduction_percent: %.3f\n", rmseReduction);
fprintf(fid, "baseline_mean_abs_error: %.3f\n", baselineMeanAbsError);
fprintf(fid, "raw_zero_pressure_variance: %.3f\n", rawNoiseVar);
fprintf(fid, "corrected_zero_pressure_variance: %.3f\n", correctedNoiseVar);
fprintf(fid, "noise_variance_reduction_percent: %.3f\n", noiseVarReduction);
fclose(fid);

fig = figure("Visible", "off", "Color", "w");
tiledlayout(2, 1);

nexttile;
plot(sample, rawPressure, "Color", [0.6 0.6 0.6]); hold on;
plot(sample, truePressure, "g", "LineWidth", 1.2);
plot(sample, corrected, "b", "LineWidth", 1.2);
grid on;
title("EventSense-IP MATLAB Algorithm Result");
legend("raw - initial baseline", "true pressure", "corrected", "Location", "best");
xlabel("sample");
ylabel("ADC count");

nexttile;
stem(sample, eventFlag, "r", "Marker", "none");
grid on;
title("Event Output");
xlabel("sample");
ylabel("event flag");
ylim([-0.1 1.2]);

exportgraphics(fig, figurePath, "Resolution", 150);
close(fig);

disp("MATLAB EventSense run complete.");
disp("Output CSV:");
disp(outputPath);
disp("Metrics:");
disp(metricsPath);
disp("Figure:");
disp(figurePath);

