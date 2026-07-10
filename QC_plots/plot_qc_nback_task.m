%% 2-back Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% 2-back task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-nback_beh.tsv
%
% Outputs:
%   nback_task_QC_summary.csv
%   nback_task_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Accuracy
%   - Hit rate and false-alarm rate
%   - d-prime and criterion
%   - Median RT for correct target trials
%   - Response rate
%   - Fast and slow RT rates
%   - QC flags
%
% Requirements:
%   Statistics and Machine Learning Toolbox
%% ========================================================================


clearvars; clc; close all;
rng(1);
%% Paths
rootDir = '';  % BIDS root directory
taskName = 'nback'; % task label used in filenames
outDir = fullfile(rootDir, 'QC_nback_task');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% Column names
col_trial    = 'trial';
col_stim     = 'stim';
col_rt       = 'rt';
col_response = 'response';
col_target   = 'target';
col_correct  = 'correctness';

%% Response coding
missingResponseCodes = ["", "nan", "n/a", "na", "none", "0"];

%% RT unit
rt_is_ms = false;   % set true if RT is in milliseconds

%% Find files
files = dir(fullfile(rootDir, 'sub-*', 'beh', ...
    sprintf('sub-*_task-%s_beh.tsv', taskName)));

fprintf('Found %d 2-back files.\n', numel(files));

if isempty(files)
    error('No files found. Check taskName and file pattern.');
end

summaryAll = table();

%% Loop subjects
for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    requiredCols = {col_trial, col_stim, col_rt, col_response, col_target, col_correct};

    for c = 1:numel(requiredCols)
        if ~ismember(requiredCols{c}, T.Properties.VariableNames)
            error('Column "%s" not found in %s', requiredCols{c}, files(i).name);
        end
    end

    %% Extract variables
    response = lower(strtrim(string(T.(col_response))));
    rt = T.(col_rt);
    correct = T.(col_correct);
    targetVar = T.(col_target);

    if rt_is_ms
        rt = rt ./ 1000;
    end

    rt(rt <= 0) = NaN;

    nTrials = height(T);

    %% Define target trials
    if isnumeric(targetVar)
        isTarget = targetVar == 1;
    else
        targetStr = lower(strtrim(string(targetVar)));
        isTarget = targetStr == "1" | ...
                   targetStr == "target" | ...
                   targetStr == "yes" | ...
                   targetStr == "true";
    end

    isNonTarget = ~isTarget;

    %% Exclude first two trials from SDT classification
    validTrial = true(nTrials,1);
    if nTrials >= 2
        validTrial(1:2) = false;
    end

    isTarget = isTarget & validTrial;
    isNonTarget = isNonTarget & validTrial;

    %% Define response presence
    hasResponse = ~ismember(response, missingResponseCodes);

    %% SDT outcomes
    hit = isTarget & hasResponse;
    miss = isTarget & ~hasResponse;

    falseAlarm = isNonTarget & hasResponse;
    correctRejection = isNonTarget & ~hasResponse;

    nTargets = sum(isTarget);
    nNonTargets = sum(isNonTarget);

    nHits = sum(hit);
    nMisses = sum(miss);

    nFalseAlarms = sum(falseAlarm);
    nCorrectRejections = sum(correctRejection);

    hitRate = nHits / nTargets;
    missRate = nMisses / nTargets;

    falseAlarmRate = nFalseAlarms / nNonTargets;
    correctRejectionRate = nCorrectRejections / nNonTargets;

    %% d-prime with log-linear correction
    hitRate_corr = (nHits + 0.5) / (nTargets + 1);
    faRate_corr  = (nFalseAlarms + 0.5) / (nNonTargets + 1);

    dprime = norminv(hitRate_corr) - norminv(faRate_corr);
    criterion = -0.5 * (norminv(hitRate_corr) + norminv(faRate_corr));

    %% Accuracy and RT
    accuracy = mean(correct(validTrial), 'omitnan');

    medianRT_allResponses = median(rt(hasResponse), 'omitnan');
    medianRT_correctTargets = median(rt(hit), 'omitnan');

    fastRT_rate = mean(rt(hasResponse) < 0.2, 'omitnan');
    slowRT_rate = mean(rt(hasResponse) > 2.5, 'omitnan');

    responseRate = mean(hasResponse(validTrial), 'omitnan');

    %% Store row
    row = table( ...
        string(subID), ...
        nTrials, ...
        nTargets, ...
        nNonTargets, ...
        nHits, ...
        nMisses, ...
        nFalseAlarms, ...
        nCorrectRejections, ...
        accuracy, ...
        hitRate, ...
        missRate, ...
        falseAlarmRate, ...
        correctRejectionRate, ...
        dprime, ...
        criterion, ...
        medianRT_allResponses, ...
        medianRT_correctTargets, ...
        responseRate, ...
        fastRT_rate, ...
        slowRT_rate, ...
        'VariableNames', { ...
        'participant_id', ...
        'n_trials', ...
        'n_targets', ...
        'n_nontargets', ...
        'n_hits', ...
        'n_misses', ...
        'n_false_alarms', ...
        'n_correct_rejections', ...
        'accuracy', ...
        'hit_rate', ...
        'miss_rate', ...
        'false_alarm_rate', ...
        'correct_rejection_rate', ...
        'dprime', ...
        'criterion', ...
        'median_rt_all_responses', ...
        'median_rt_correct_targets', ...
        'response_rate', ...
        'fast_rt_rate', ...
        'slow_rt_rate'});

    summaryAll = [summaryAll; row]; %#ok<AGROW>
end

%% QC flags
summaryAll.flag_low_accuracy     = summaryAll.accuracy < 0.55;
summaryAll.flag_low_dprime       = summaryAll.dprime < 0.5;
summaryAll.flag_high_false_alarm = summaryAll.false_alarm_rate > 0.30;
summaryAll.flag_high_miss_rate   = summaryAll.miss_rate > 0.50;
summaryAll.flag_fast_rt          = summaryAll.median_rt_correct_targets < 0.20;

summaryAll.flag_any_qc = summaryAll.flag_low_accuracy | ...
                         summaryAll.flag_low_dprime | ...
                         summaryAll.flag_high_false_alarm | ...
                         summaryAll.flag_high_miss_rate | ...
                         summaryAll.flag_fast_rt;

%% Save tables
summaryFile = fullfile(outDir, 'nback_task_QC_summary.csv');
flagFile    = fullfile(outDir, 'nback_task_QC_flags.csv');

writetable(summaryAll, summaryFile);
writetable(summaryAll, flagFile);

fprintf('\nSaved summary table:\n%s\n', summaryFile);
fprintf('Saved QC flag table:\n%s\n', flagFile);

%% Colours
colBlue   = [0.20 0.45 0.85];
colRed    = [0.90 0.35 0.25];
colPurple = [0.55 0.35 0.80];
colGrey   = [0.30 0.30 0.30];

%% Plot 1: d-prime distribution
figure('Color','w','Position',[100 100 580 540]);
hold on;

y = summaryAll.dprime;
y = y(~isnan(y));

[f, yi] = ksdensity(y);
f = f ./ max(f) * 0.30;

fill([1-f, fliplr(1+f)], [yi, fliplr(yi)], ...
     colBlue, 'FaceAlpha',0.30, ...
     'EdgeColor',colBlue, 'LineWidth',2.2);

jitter = (rand(size(y)) - 0.5) * 0.18;

scatter(1 + jitter, y, 48, ...
    'MarkerFaceColor',colBlue, ...
    'MarkerEdgeColor','k', ...
    'LineWidth',0.6, ...
    'MarkerFaceAlpha',0.78, ...
    'MarkerEdgeAlpha',0.35);

yline(0, '--', 'Chance', ...
    'Color',[0.25 0.25 0.25], ...
    'LineWidth',2.0, ...
    'FontSize',14, ...
    'FontWeight','bold', ...
    'LabelHorizontalAlignment','right');

xlim([0.45 1.55]);
xticks(1);
xticklabels({'2-back'});
ylim([-2,6]);
yticks([-2:2:6]);
ylabel('d''', 'FontSize',16, 'FontWeight','bold');
title('2-back target detection sensitivity', ...
    'FontSize',16, 'FontWeight','bold');

set(gca, 'FontSize',16, ...
    'FontWeight','bold', ...
    'LineWidth',2, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'nback_task_dprime_distribution.png'));
saveas(gcf, fullfile(outDir, 'nback_task_dprime_distribution.fig'));

%% Plot 2: Hit rate vs false alarm rate
figure('Color','w','Position',[100 100 700 550]);
hold on;

dataCell = {summaryAll.hit_rate * 100, summaryAll.false_alarm_rate * 100};
xPos = [1 2];
cols = [colBlue; colRed];

for g = 1:2

    y = dataCell{g};
    y = y(~isnan(y));

    [f, yi] = ksdensity(y);
    f = f ./ max(f) * 0.28;

    fill([xPos(g)-f, fliplr(xPos(g)+f)], ...
         [yi, fliplr(yi)], ...
         cols(g,:), ...
         'FaceAlpha',0.30, ...
         'EdgeColor',cols(g,:), ...
         'LineWidth',2.2);

    jitter = (rand(size(y)) - 0.5) * 0.18;

    scatter(xPos(g) + jitter, y, 48, ...
        'MarkerFaceColor',cols(g,:), ...
        'MarkerEdgeColor','k', ...
        'LineWidth',0.6, ...
        'MarkerFaceAlpha',0.78, ...
        'MarkerEdgeAlpha',0.35);
end

xlim([0.4 2.6]);
ylim([0 100]);

xticks([1 2]);
xticklabels({'Hit rate','False alarm rate'});

ylabel('Rate (%)', 'FontSize',20, 'FontWeight','bold');
title('2-back response accuracy components', ...
    'FontSize',22, 'FontWeight','bold');

set(gca, 'FontSize',18, ...
    'FontWeight','bold', ...
    'LineWidth',2.2, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'nback_task_hit_false_alarm_rates.png'));
saveas(gcf, fullfile(outDir, 'nback_task_hit_false_alarm_rates.fig'));

%% Plot 3: Median RT for correct target trials
figure('Color','w','Position',[100 100 580 540]);
hold on;

y = summaryAll.median_rt_correct_targets;
y = y(~isnan(y));

[f, yi] = ksdensity(y);
f = f ./ max(f) * 0.30;

fill([1-f, fliplr(1+f)], [yi, fliplr(yi)], ...
     colPurple, 'FaceAlpha',0.30, ...
     'EdgeColor',colPurple, 'LineWidth',2.2);

jitter = (rand(size(y)) - 0.5) * 0.18;

scatter(1 + jitter, y, 48, ...
    'MarkerFaceColor',colPurple, ...
    'MarkerEdgeColor','k', ...
    'LineWidth',0.6, ...
    'MarkerFaceAlpha',0.78, ...
    'MarkerEdgeAlpha',0.35);

xlim([0.45 1.55]);
xticks(1);
xticklabels({'Correct targets'});

ylabel('Median RT (s)', 'FontSize',20, 'FontWeight','bold');
title('2-back response speed', ...
    'FontSize',22, 'FontWeight','bold');

set(gca, 'FontSize',18, ...
    'FontWeight','bold', ...
    'LineWidth',2.2, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'nback_task_median_RT_distribution.png'));
saveas(gcf, fullfile(outDir, 'nback_task_median_RT_distribution.fig'));

%% Plot 4: QC flag summary
figure('Color','w','Position',[100 100 750 500]);

flagCounts = [
    sum(summaryAll.flag_low_accuracy)
    sum(summaryAll.flag_low_dprime)
    sum(summaryAll.flag_high_false_alarm)
    sum(summaryAll.flag_high_miss_rate)
    sum(summaryAll.flag_fast_rt)
];

bar(flagCounts, 'FaceColor',colGrey, 'EdgeColor','none');

xticklabels({'Low accuracy','Low d''','High FA','High miss','Fast RT'});
xtickangle(30);

ylabel('Number of participants', 'FontSize',18, 'FontWeight','bold');
title('2-back QC flags', 'FontSize',22, 'FontWeight','bold');

set(gca, 'FontSize',15, ...
    'FontWeight','bold', ...
    'LineWidth',2.0, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'nback_task_QC_flags.png'));
saveas(gcf, fullfile(outDir, 'nback_task_QC_flags.fig'));

%% Display summary
fprintf('\n============================================================\n');
fprintf('2-back QC complete.\n');
fprintf('Outputs saved in:\n%s\n', outDir);
fprintf('============================================================\n');

fprintf('\nGroup summary:\n');
fprintf('Mean dprime: %.3f ± %.3f\n', ...
    mean(summaryAll.dprime,'omitnan'), ...
    std(summaryAll.dprime,'omitnan'));

fprintf('Mean hit rate: %.1f%% ± %.1f%%\n', ...
    mean(summaryAll.hit_rate,'omitnan')*100, ...
    std(summaryAll.hit_rate,'omitnan')*100);

fprintf('Mean false alarm rate: %.1f%% ± %.1f%%\n', ...
    mean(summaryAll.false_alarm_rate,'omitnan')*100, ...
    std(summaryAll.false_alarm_rate,'omitnan')*100);

fprintf('Median RT correct targets: %.3f ± %.3f s\n', ...
    mean(summaryAll.median_rt_correct_targets,'omitnan'), ...
    std(summaryAll.median_rt_correct_targets,'omitnan'));

fprintf('Number flagged for any QC issue: %d / %d\n', ...
    sum(summaryAll.flag_any_qc), ...
    height(summaryAll));