%% Bar Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% Bar Task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-bar_beh.tsv
%
% Outputs:
%   bar_task_QC_summary.csv
%   bar_task_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Accuracy
%   - Hit rate and false-alarm rate
%   - d-prime
%   - Median RT on correct trials
%   - Load-specific performance
%   - QC flags
%
% Requirements:
%   Statistics and Machine Learning Toolbox
% ========================================================================

clearvars; clc; close all;
rng(1);

%% Paths
rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_bar_task');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% Find files
files = dir(fullfile(rootDir, 'sub-*', 'beh', 'sub-*_task-bar_beh.tsv'));

fprintf('Found %d Bar Task files.\n', numel(files));

%% Settings
loads = [4 6];

summaryAll = table();

%% Loop subjects
for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    % Extract subject ID from filename
    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    % Standardise response
    resp = lower(string(T.response));

    % z = change, m = no change
    resp_change = resp == "z";
    resp_nochange = resp == "m";

    % Ground truth
    isChange   = T.change_present == 1;
    isNoChange = T.change_present == 0;

    % Correct response
    correct = (isChange & resp_change) | (isNoChange & resp_nochange);

    % Valid RT
    rt = T.rt;
    rt(rt <= 0) = NaN;

    %% Overall metrics
    nTrials = height(T);
    accuracy = mean(correct, 'omitnan');

    hitRate = mean(resp_change(isChange), 'omitnan');
    faRate  = mean(resp_change(isNoChange), 'omitnan');

    % log-linear correction for d'
    nChange   = sum(isChange);
    nNoChange = sum(isNoChange);

    hits = sum(resp_change & isChange);
    fas  = sum(resp_change & isNoChange);

    hitRate_corr = (hits + 0.5) / (nChange + 1);
    faRate_corr  = (fas  + 0.5) / (nNoChange + 1);

    dprime = norminv(hitRate_corr) - norminv(faRate_corr);

    medianRT = median(rt(correct), 'omitnan');

    %% Store overall row
    row = table(string(subID), nTrials, accuracy, hitRate, faRate, dprime, medianRT, ...
        'VariableNames', {'participant_id','n_trials','accuracy','hit_rate','false_alarm_rate','dprime','median_rt_correct'});

    %% Load-specific metrics
    for L = loads

        idxL = T.load == L;

        isChangeL   = isChange & idxL;
        isNoChangeL = isNoChange & idxL;

        correctL = correct(idxL);
        rtL = rt(idxL);

        resp_change_L = resp_change(idxL);
        isChange_sub = isChange(idxL);
        isNoChange_sub = isNoChange(idxL);

        accL = mean(correctL, 'omitnan');

        nChangeL   = sum(isChange_sub);
        nNoChangeL = sum(isNoChange_sub);

        hitsL = sum(resp_change_L & isChange_sub);
        fasL  = sum(resp_change_L & isNoChange_sub);

        hitRateL = mean(resp_change_L(isChange_sub), 'omitnan');
        faRateL  = mean(resp_change_L(isNoChange_sub), 'omitnan');

        hitRateL_corr = (hitsL + 0.5) / (nChangeL + 1);
        faRateL_corr  = (fasL  + 0.5) / (nNoChangeL + 1);

        dprimeL = norminv(hitRateL_corr) - norminv(faRateL_corr);
        medRTL  = median(rtL(correctL), 'omitnan');

        row.(sprintf('accuracy_load%d', L)) = accL;
        row.(sprintf('hit_rate_load%d', L)) = hitRateL;
        row.(sprintf('false_alarm_rate_load%d', L)) = faRateL;
        row.(sprintf('dprime_load%d', L)) = dprimeL;
        row.(sprintf('median_rt_correct_load%d', L)) = medRTL;
    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>
end

%% Save summary table
summaryFile = fullfile(outDir, 'bar_task_QC_summary.csv');
writetable(summaryAll, summaryFile);
fprintf('\nSaved summary table:\n%s\n', summaryFile);

%% ========================================================================
% QC flags
% ========================================================================

summaryAll.flag_low_accuracy = summaryAll.accuracy < 0.55;
summaryAll.flag_low_dprime   = summaryAll.dprime < 0.5;
summaryAll.flag_fast_rt      = summaryAll.median_rt_correct < 0.2;
summaryAll.flag_any_qc       = summaryAll.flag_low_accuracy | ...
                               summaryAll.flag_low_dprime | ...
                               summaryAll.flag_fast_rt;

qcFlagFile = fullfile(outDir, 'bar_task_QC_flags.csv');
writetable(summaryAll, qcFlagFile);

fprintf('Saved QC flag table:\n%s\n', qcFlagFile);
%% ========================================================================
% Load data for plots
% ========================================================================

summaryAll = readtable(fullfile(outDir, 'bar_task_QC_summary.csv'));
%% ========================================================================
% Plot 1: d-prime by load
% ========================================================================

figure('Color','w','Position',[100 100 700 550]);
hold on;

d4 = summaryAll.dprime_load4;
d6 = summaryAll.dprime_load6;

dataCell = {d4, d6};
xPos = [1 2];

cols = [
    0.20 0.45 0.85;   % blue
    0.90 0.35 0.25    % coral/red
];

for g = 1:2

    y = dataCell{g};
    y = y(~isnan(y));

    % Kernel density for violin
    [f, yi] = ksdensity(y);
    f = f ./ max(f) * 0.28;

    % Violin shape
    fill([xPos(g)-f, fliplr(xPos(g)+f)], ...
         [yi, fliplr(yi)], ...
         cols(g,:), ...
         'FaceAlpha', 0.28, ...
         'EdgeColor', cols(g,:), ...
         'LineWidth', 2.2);

    % Individual participant dots
    jitter = (rand(size(y)) - 0.5) * 0.18;
    scatter(xPos(g) + jitter, y, 42, ...
        'MarkerFaceColor', cols(g,:), ...
        'MarkerEdgeColor', 'k', ...
        'LineWidth', 0.6, ...
        'MarkerFaceAlpha', 0.75, ...
        'MarkerEdgeAlpha', 0.35);

end

% Chance line
yline(0, '--', 'Chance', ...
    'Color', [0.25 0.25 0.25], ...
    'LineWidth', 2.0, ...
    'FontSize', 14, ...
    'FontWeight', 'bold', ...
    'LabelHorizontalAlignment','right', ...
    'LabelVerticalAlignment','bottom');

xlim([0.4 2.6]);
ylim([-2 4]);

xticks([1 2]);
xticklabels({'Load 4','Load 6'});
yticks([-2:2:4]);

ylabel('d''', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Bar Task sensitivity by memory load', ...
    'FontSize', 22, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 18, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'bar_task_dprime_by_load_violin_bold.png'));
saveas(gcf, fullfile(outDir, 'bar_task_dprime_by_load_violin_bold.fig'));

%% ========================================================================
% Plot 2: Accuracy by load
% ========================================================================

figure('Color','w','Position',[100 100 700 550]);
hold on;

acc4 = summaryAll.accuracy_load4 * 100;
acc6 = summaryAll.accuracy_load6 * 100;

dataCell = {acc4, acc6};
xPos = [1 2];

cols = [
    0.20 0.45 0.85;   % blue
    0.90 0.35 0.25    % coral/red
];

for g = 1:2

    y = dataCell{g};
    y = y(~isnan(y));

    % Kernel density for violin
    [f, yi] = ksdensity(y);
    f = f ./ max(f) * 0.28;

    % Violin shape
    fill([xPos(g)-f, fliplr(xPos(g)+f)], ...
         [yi, fliplr(yi)], ...
         cols(g,:), ...
         'FaceAlpha', 0.28, ...
         'EdgeColor', cols(g,:), ...
         'LineWidth', 2.2);

    % Individual participant dots
    jitter = (rand(size(y)) - 0.5) * 0.18;
    scatter(xPos(g) + jitter, y, 42, ...
        'MarkerFaceColor', cols(g,:), ...
        'MarkerEdgeColor', 'k', ...
        'LineWidth', 0.6, ...
        'MarkerFaceAlpha', 0.75, ...
        'MarkerEdgeAlpha', 0.35);
end

% Chance line
yline(50, '--', 'Chance', ...
    'Color', [0.25 0.25 0.25], ...
    'LineWidth', 2.0, ...
    'FontSize', 14, ...
    'FontWeight', 'bold', ...
    'LabelHorizontalAlignment','right', ...
    'LabelVerticalAlignment','bottom');

xlim([0.4 2.6]);
ylim([0 100]);

xticks([1 2]);
xticklabels({'Load 4','Load 6'});
yticks(0:25:100);

ylabel('Accuracy (%)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Bar Task accuracy by memory load', ...
    'FontSize', 22, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 18, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'bar_task_accuracy_by_load_violin_bold.png'));
saveas(gcf, fullfile(outDir, 'bar_task_accuracy_by_load_violin_bold.fig'));