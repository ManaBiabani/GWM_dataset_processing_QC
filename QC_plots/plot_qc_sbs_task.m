%% Symbol Search Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% Symbol Search Task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-sbs_beh.tsv
%
% Outputs:
%   sbs_QC_summary.csv
%   sbs_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Total correct score
%   - Accuracy
%   - Median RT for all valid responses
%   - Median RT for correct responses
%   - Omission rate
%   - QC flags
%
% Requirements:
%   Statistics and Machine Learning Toolbox
% ========================================================================

clearvars; clc; close all;
rng(1);
%% Paths
rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_symbol_search');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% Find Symbol Search files
files = dir(fullfile(rootDir, 'sub-*', 'beh', 'sub-*_task-sbs_beh.tsv'));

fprintf('Found %d Symbol Search files.\n', numel(files));

summaryAll = table();

%% Loop through participants
for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    %% Subject ID
    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    %% Basic variables
    nTrials = height(T);

    correct = T.correct;
    rt = T.rt;

    % Clean RT
    rt(rt <= 0) = NaN;

    % Valid response
    response = string(T.response);
    hasResponse = response ~= "" & response ~= "n/a" & response ~= "NaN";

    %% Core QC metrics

    % Accuracy
    accuracy = mean(correct == 1, 'omitnan');

    % Median RT for all valid responses
    medianRT = median(rt(hasResponse), 'omitnan');

    % Median RT for correct responses only
    medianRT_correct = median(rt(correct == 1 & hasResponse), 'omitnan');

    % Number of completed/answered trials
    nAnswered = sum(hasResponse);

    % Omission rate
    omissionRate = 1 - (nAnswered / nTrials);

    % Total correct score
    % IMPORTANT: total_correct_sum is cumulative, so take the maximum
    if ismember('total_correct_sum', T.Properties.VariableNames)
        totalCorrect = max(T.total_correct_sum, [], 'omitnan');
    else
        totalCorrect = sum(correct == 1, 'omitnan');
    end

    %% Store row
    row = table( ...
        string(subID), ...
        nTrials, ...
        nAnswered, ...
        totalCorrect, ...
        accuracy, ...
        medianRT, ...
        medianRT_correct, ...
        omissionRate, ...
        'VariableNames', { ...
        'participant_id', ...
        'n_trials', ...
        'n_answered', ...
        'total_correct', ...
        'accuracy', ...
        'median_rt', ...
        'median_rt_correct', ...
        'omission_rate'});

    summaryAll = [summaryAll; row]; %#ok<AGROW>

end

%% Save summary table
summaryFile = fullfile(outDir, 'sbs_QC_summary.csv');
writetable(summaryAll, summaryFile);

fprintf('\nSaved summary table:\n%s\n', summaryFile);

%% ========================================================================
% QC flags
% ========================================================================

summaryAll.flag_low_accuracy = summaryAll.accuracy < 0.60;
summaryAll.flag_fast_rt      = summaryAll.median_rt < 0.20;
summaryAll.flag_high_omission = summaryAll.omission_rate > 0.20;

% Total correct outlier: more than 3 SD below sample mean
tcMean = mean(summaryAll.total_correct, 'omitnan');
tcSD   = std(summaryAll.total_correct, 'omitnan');

summaryAll.flag_low_total_correct = summaryAll.total_correct < (tcMean - 3*tcSD);

summaryAll.flag_any_qc = summaryAll.flag_low_accuracy | ...
                         summaryAll.flag_fast_rt | ...
                         summaryAll.flag_high_omission | ...
                         summaryAll.flag_low_total_correct;

qcFlagFile = fullfile(outDir, 'sbs_QC_flags.csv');
writetable(summaryAll, qcFlagFile);

fprintf('Saved QC flag table:\n%s\n', qcFlagFile);

%% ========================================================================
% Helper settings for plotting
% ========================================================================

blueCol = [0.20 0.45 0.85];

%% ========================================================================
% Plot 1: Total correct distribution - PRIMARY QC FIGURE
% ========================================================================

figure('Color','w','Position',[100 100 650 540]);
hold on;

y = summaryAll.total_correct;
y = y(~isnan(y));

xPos = 1;

% Violin density
[f, yi] = ksdensity(y);
f = f ./ max(f) * 0.28;

fill([xPos-f, fliplr(xPos+f)], ...
     [yi, fliplr(yi)], ...
     blueCol, ...
     'FaceAlpha', 0.30, ...
     'EdgeColor', blueCol, ...
     'LineWidth', 2.2);

% Individual dots
jitter = (rand(size(y)) - 0.5) * 0.18;
scatter(xPos + jitter, y, 48, ...
    'MarkerFaceColor', blueCol, ...
    'MarkerEdgeColor', 'k', ...
    'LineWidth', 0.7, ...
    'MarkerFaceAlpha', 0.75, ...
    'MarkerEdgeAlpha', 0.35);

% Median line
medY = median(y, 'omitnan');
plot([xPos-0.22 xPos+0.22], [medY medY], ...
    'k-', 'LineWidth', 3);

xlim([0.45 1.55]);
xticks(1);
xticklabels({'Symbol Search'});
ylim([0 80]);
yticks([0:20:80]);

ylabel('Total correct score', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Symbol Search performance', ...
    'FontSize', 16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 18, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'sbs_total_correct_violin.png'));
saveas(gcf, fullfile(outDir, 'sbs_total_correct_violin.fig'));

%% ========================================================================
% Plot 2: Accuracy distribution
% ========================================================================

figure('Color','w','Position',[100 100 650 540]);
hold on;

y = summaryAll.accuracy * 100;
y = y(~isnan(y));

xPos = 1;

[f, yi] = ksdensity(y);
f = f ./ max(f) * 0.28;

fill([xPos-f, fliplr(xPos+f)], ...
     [yi, fliplr(yi)], ...
     blueCol, ...
     'FaceAlpha', 0.30, ...
     'EdgeColor', blueCol, ...
     'LineWidth', 2.2);

jitter = (rand(size(y)) - 0.5) * 0.18;
scatter(xPos + jitter, y, 48, ...
    'MarkerFaceColor', blueCol, ...
    'MarkerEdgeColor', 'k', ...
    'LineWidth', 0.7, ...
    'MarkerFaceAlpha', 0.75, ...
    'MarkerEdgeAlpha', 0.35);

medY = median(y, 'omitnan');
plot([xPos-0.22 xPos+0.22], [medY medY], ...
    'k-', 'LineWidth', 3);

xlim([0.45 1.55]);
ylim([0 105]);

xticks(1);
xticklabels({'Symbol Search'});

ylabel('Accuracy (%)', ...
    'FontSize', 20, ...
    'FontWeight','bold');

title('Symbol Search accuracy', ...
    'FontSize', 22, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 18, ...
    'FontWeight','bold', ...
    'LineWidth', 2.2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'sbs_accuracy_violin.png'));
saveas(gcf, fullfile(outDir, 'sbs_accuracy_violin.fig'));

%% ========================================================================
% Plot 3: Median RT distribution
% ========================================================================

figure('Color','w','Position',[100 100 650 540]);
hold on;

y = summaryAll.median_rt_correct;
y = y(~isnan(y));

xPos = 1;

[f, yi] = ksdensity(y);
f = f ./ max(f) * 0.28;

fill([xPos-f, fliplr(xPos+f)], ...
     [yi, fliplr(yi)], ...
     blueCol, ...
     'FaceAlpha', 0.30, ...
     'EdgeColor', blueCol, ...
     'LineWidth', 2.2);

jitter = (rand(size(y)) - 0.5) * 0.18;
scatter(xPos + jitter, y, 48, ...
    'MarkerFaceColor', blueCol, ...
    'MarkerEdgeColor', 'k', ...
    'LineWidth', 0.7, ...
    'MarkerFaceAlpha', 0.75, ...
    'MarkerEdgeAlpha', 0.35);

medY = median(y, 'omitnan');
plot([xPos-0.22 xPos+0.22], [medY medY], ...
    'k-', 'LineWidth', 3);

xlim([0.45 1.55]);

xticks(1);
xticklabels({'Symbol Search'});

ylabel('Median RT on correct trials (s)', ...
    'FontSize', 20, ...
    'FontWeight','bold');

title('Symbol Search response time', ...
    'FontSize', 22, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 18, ...
    'FontWeight','bold', ...
    'LineWidth', 2.2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'sbs_median_RT_violin.png'));
saveas(gcf, fullfile(outDir, 'sbs_median_RT_violin.fig'));

%% ========================================================================
% Print group summary
% ========================================================================

fprintf('\n================ Symbol Search QC Summary ================\n');
fprintf('N participants: %d\n', height(summaryAll));
fprintf('Total correct: %.2f ± %.2f\n', ...
    mean(summaryAll.total_correct,'omitnan'), ...
    std(summaryAll.total_correct,'omitnan'));

fprintf('Accuracy: %.2f ± %.2f %%\n', ...
    mean(summaryAll.accuracy,'omitnan')*100, ...
    std(summaryAll.accuracy,'omitnan')*100);

fprintf('Median RT correct: %.3f ± %.3f s\n', ...
    mean(summaryAll.median_rt_correct,'omitnan'), ...
    std(summaryAll.median_rt_correct,'omitnan'));

fprintf('Participants flagged: %d\n', sum(summaryAll.flag_any_qc));
fprintf('Outputs saved in:\n%s\n', outDir);