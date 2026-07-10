%% Orientation Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% Orientation Task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-ort_beh.tsv
%
% Outputs:
%   ort_task_QC_summary.csv
%   ort_task_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Mean and median absolute orientation error
%   - Load-specific absolute error
%   - Circular precision estimate
%   - Missing-trial rate
%   - QC flags
%
% Requirements:
%   Statistics and Machine Learning Toolbox
% ========================================================================

clearvars; clc; close all;
rng(1);
%% ========================================================================
% Paths
% ========================================================================

rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_ort_task');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% ========================================================================
% Find files
% ========================================================================

files = dir(fullfile(rootDir, ...
    'sub-*', ...
    'beh', ...
    'sub-*_task-ort_beh.tsv'));

fprintf('Found %d ORT files.\n', numel(files));

%% ========================================================================
% Settings
% ========================================================================

loads = [2 4];

summaryAll = table();

%% ========================================================================
% Loop participants
% ========================================================================

for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);

    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    %% Subject ID
    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    %% Extract variables
    absErr = T.abs_error_deg;
    errRaw = T.error_deg;
    loadVar = T.set_size;

    %% Remove invalid trials
    validIdx = ~isnan(absErr);

    absErr = absErr(validIdx);
    errRaw = errRaw(validIdx);
    loadVar = loadVar(validIdx);

    %% Trial counts
    nTrials = height(T);
    nValid  = sum(validIdx);
    missingRate = 1 - (nValid / nTrials);

    %% Overall metrics
    meanAbsErr   = mean(absErr, 'omitnan');
    medianAbsErr = median(absErr, 'omitnan');
    sdAbsErr     = std(absErr, 'omitnan');

    %% Circular precision estimate
    circSD = circ_std(deg2rad(errRaw));
    precision = 1 / circSD;

    %% Create row
    row = table( ...
        string(subID), ...
        nTrials, ...
        nValid, ...
        missingRate, ...
        meanAbsErr, ...
        medianAbsErr, ...
        sdAbsErr, ...
        precision, ...
        'VariableNames', ...
        {'participant_id', ...
         'n_trials', ...
         'n_valid_trials', ...
         'missing_rate', ...
         'mean_abs_error_deg', ...
         'median_abs_error_deg', ...
         'sd_abs_error_deg', ...
         'precision_estimate'});

    %% ====================================================================
    % Load-specific metrics
    % ====================================================================

    for L = loads

        idxL = loadVar == L;

        absErrL = absErr(idxL);
        errRawL = errRaw(idxL);

        row.(sprintf('mean_abs_error_load%d', L)) = ...
            mean(absErrL, 'omitnan');

        row.(sprintf('median_abs_error_load%d', L)) = ...
            median(absErrL, 'omitnan');

        row.(sprintf('sd_abs_error_load%d', L)) = ...
            std(absErrL, 'omitnan');

        circSDL = circ_std(deg2rad(errRawL));

        row.(sprintf('precision_load%d', L)) = ...
            1 / circSDL;
    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>

end

%% ========================================================================
% Save summary table
% ========================================================================

summaryFile = fullfile(outDir, 'ort_task_QC_summary.csv');

writetable(summaryAll, summaryFile);

fprintf('\nSaved summary table:\n%s\n', summaryFile);

%% ========================================================================
% QC flags
% ========================================================================

summaryAll.flag_high_error = ...
    summaryAll.median_abs_error_deg > 45;

summaryAll.flag_missing_trials = ...
    summaryAll.missing_rate > 0.20;

summaryAll.flag_low_precision = ...
    summaryAll.precision_estimate < 1;

summaryAll.flag_any_qc = ...
    summaryAll.flag_high_error | ...
    summaryAll.flag_missing_trials | ...
    summaryAll.flag_low_precision;

qcFile = fullfile(outDir, 'ort_task_QC_flags.csv');

writetable(summaryAll, qcFile);

fprintf('Saved QC flags:\n%s\n', qcFile);

%% ========================================================================
% Plot 1: Absolute error by load
% ========================================================================

figure('Color','w','Position',[100 100 700 550]);
hold on;

e2 = summaryAll.median_abs_error_load2;
e4 = summaryAll.median_abs_error_load4;

dataCell = {e2, e4};
xPos = [1 2];

cols = [
    0.20 0.55 0.90;   % blue
    0.90 0.40 0.25    % orange/red
];

for g = 1:2

    y = dataCell{g};
    y = y(~isnan(y));

    %% Violin density
    [f, yi] = ksdensity(y);

    f = f ./ max(f) * 0.28;

    %% Violin
    fill([xPos(g)-f, fliplr(xPos(g)+f)], ...
         [yi, fliplr(yi)], ...
         cols(g,:), ...
         'FaceAlpha', 0.30, ...
         'EdgeColor', cols(g,:), ...
         'LineWidth', 2.2);

    %% Participant dots
    jitter = (rand(size(y)) - 0.5) * 0.18;

    scatter(xPos(g) + jitter, y, 42, ...
        'MarkerFaceColor', cols(g,:), ...
        'MarkerEdgeColor', 'k', ...
        'LineWidth', 0.6, ...
        'MarkerFaceAlpha', 0.75, ...
        'MarkerEdgeAlpha', 0.35);

end

xlim([0.4 2.6]);

xticks([1 2]);
xticklabels({'Load 2','Load 4'});
ylim([-30,60])
yticks([-30:30:60])
ylabel('Median absolute error (degrees)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Orientation Task recall error by memory load', ...
    'FontSize', 16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 16, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_abs_error_by_load_violin.png'));

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_abs_error_by_load_violin.fig'));

%% ========================================================================
% Plot 2: Overall error distribution
% ========================================================================

figure('Color','w','Position',[100 100 600 500]);

histogram(summaryAll.median_abs_error_deg, ...
    18, ...
    'FaceColor',[0.30 0.30 0.30], ...
    'EdgeColor','none');

xlabel('Median absolute error (degrees)', ...
    'FontSize',18, ...
    'FontWeight','bold');

ylabel('Number of participants', ...
    'FontSize',18, ...
    'FontWeight','bold');

title('Orientation Task error distribution', ...
    'FontSize',20, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',16, ...
    'FontWeight','bold', ...
    'LineWidth',2, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_error_distribution.png'));

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_error_distribution.fig'));

%% ========================================================================
% Orientation Task (ORT) QC
% ------------------------------------------------------------------------
% Continuous recall WM task
% Primary metric: absolute orientation error
% Lower error = better performance
% ========================================================================

clear; clc; close all;

%% ========================================================================
% Paths
% ========================================================================

rootDir = '/fs04/so34/Mana_GWM/bids_beh_out/';
outDir  = fullfile(rootDir, 'QC_ort_task');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% ========================================================================
% Find files
% ========================================================================

files = dir(fullfile(rootDir, ...
    'sub-*', ...
    'beh', ...
    'sub-*_task-ort_beh.tsv'));

fprintf('Found %d ORT files.\n', numel(files));

%% ========================================================================
% Settings
% ========================================================================

loads = [2 4];

summaryAll = table();

%% ========================================================================
% Loop participants
% ========================================================================

for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);

    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    %% Subject ID
    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    %% Extract variables
    absErr = T.abs_error_deg;
    errRaw = T.error_deg;
    loadVar = T.set_size;

    %% Remove invalid trials
    validIdx = ~isnan(absErr);

    absErr = absErr(validIdx);
    errRaw = errRaw(validIdx);
    loadVar = loadVar(validIdx);

    %% Trial counts
    nTrials = height(T);
    nValid  = sum(validIdx);
    missingRate = 1 - (nValid / nTrials);

    %% Overall metrics
    meanAbsErr   = mean(absErr, 'omitnan');
    medianAbsErr = median(absErr, 'omitnan');
    sdAbsErr     = std(absErr, 'omitnan');

    %% Circular precision estimate
    circSD = circ_std(deg2rad(errRaw));
    precision = 1 / circSD;

    %% Create row
    row = table( ...
        string(subID), ...
        nTrials, ...
        nValid, ...
        missingRate, ...
        meanAbsErr, ...
        medianAbsErr, ...
        sdAbsErr, ...
        precision, ...
        'VariableNames', ...
        {'participant_id', ...
         'n_trials', ...
         'n_valid_trials', ...
         'missing_rate', ...
         'mean_abs_error_deg', ...
         'median_abs_error_deg', ...
         'sd_abs_error_deg', ...
         'precision_estimate'});

    %% ====================================================================
    % Load-specific metrics
    % ====================================================================

    for L = loads

        idxL = loadVar == L;

        absErrL = absErr(idxL);
        errRawL = errRaw(idxL);

        row.(sprintf('mean_abs_error_load%d', L)) = ...
            mean(absErrL, 'omitnan');

        row.(sprintf('median_abs_error_load%d', L)) = ...
            median(absErrL, 'omitnan');

        row.(sprintf('sd_abs_error_load%d', L)) = ...
            std(absErrL, 'omitnan');

        circSDL = circ_std(deg2rad(errRawL));

        row.(sprintf('precision_load%d', L)) = ...
            1 / circSDL;
    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>

end

%% ========================================================================
% Save summary table
% ========================================================================

summaryFile = fullfile(outDir, 'ort_task_QC_summary.csv');

writetable(summaryAll, summaryFile);

fprintf('\nSaved summary table:\n%s\n', summaryFile);

%% ========================================================================
% QC flags
% ========================================================================

summaryAll.flag_high_error = ...
    summaryAll.median_abs_error_deg > 45;

summaryAll.flag_missing_trials = ...
    summaryAll.missing_rate > 0.20;

summaryAll.flag_low_precision = ...
    summaryAll.precision_estimate < 1;

summaryAll.flag_any_qc = ...
    summaryAll.flag_high_error | ...
    summaryAll.flag_missing_trials | ...
    summaryAll.flag_low_precision;

qcFile = fullfile(outDir, 'ort_task_QC_flags.csv');

writetable(summaryAll, qcFile);

fprintf('Saved QC flags:\n%s\n', qcFile);

%% ========================================================================
% Plot 1: Absolute error by load
% ========================================================================

figure('Color','w','Position',[100 100 700 550]);
hold on;

e2 = summaryAll.median_abs_error_load2;
e4 = summaryAll.median_abs_error_load4;

dataCell = {e2, e4};
xPos = [1 2];

cols = [
    0.20 0.55 0.90;   % blue
    0.90 0.40 0.25    % orange/red
];

for g = 1:2

    y = dataCell{g};
    y = y(~isnan(y));

    %% Violin density
    [f, yi] = ksdensity(y);

    f = f ./ max(f) * 0.28;

    %% Violin
    fill([xPos(g)-f, fliplr(xPos(g)+f)], ...
         [yi, fliplr(yi)], ...
         cols(g,:), ...
         'FaceAlpha', 0.30, ...
         'EdgeColor', cols(g,:), ...
         'LineWidth', 2.2);

    %% Participant dots
    jitter = (rand(size(y)) - 0.5) * 0.18;

    scatter(xPos(g) + jitter, y, 42, ...
        'MarkerFaceColor', cols(g,:), ...
        'MarkerEdgeColor', 'k', ...
        'LineWidth', 0.6, ...
        'MarkerFaceAlpha', 0.75, ...
        'MarkerEdgeAlpha', 0.35);

end

xlim([0.4 2.6]);

xticks([1 2]);
xticklabels({'Load 2','Load 4'});
ylim([-30,60])
yticks([-30:30:60])
ylabel('Median absolute error (degrees)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Orientation Task recall error by memory load', ...
    'FontSize', 16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 16, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_abs_error_by_load_violin.png'));

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_abs_error_by_load_violin.fig'));

%% ========================================================================
% Plot 2: Overall error distribution
% ========================================================================

figure('Color','w','Position',[100 100 600 500]);

histogram(summaryAll.median_abs_error_deg, ...
    18, ...
    'FaceColor',[0.30 0.30 0.30], ...
    'EdgeColor','none');

xlabel('Median absolute error (degrees)', ...
    'FontSize',18, ...
    'FontWeight','bold');

ylabel('Number of participants', ...
    'FontSize',18, ...
    'FontWeight','bold');

title('Orientation Task error distribution', ...
    'FontSize',20, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',16, ...
    'FontWeight','bold', ...
    'LineWidth',2, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_error_distribution.png'));

saveas(gcf, ...
    fullfile(outDir, ...
    'ort_task_error_distribution.fig'));

fprintf('\nORT QC complete.\nOutputs saved in:\n%s\n', outDir);
%% ========================================================================
% Circular standard deviation helper function
% ========================================================================

function s = circ_std(alpha)

R = abs(mean(exp(1i * alpha)));

s = sqrt(-2 * log(R));

end
%% ========================================================================
% Circular standard deviation helper function
% ========================================================================

function s = circ_std(alpha)

R = abs(mean(exp(1i * alpha)));

s = sqrt(-2 * log(R));

end