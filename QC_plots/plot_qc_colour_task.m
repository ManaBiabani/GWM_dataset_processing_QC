%% Colour Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% Colour Task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-clt_beh.tsv
%
% Outputs:
%   colour_task_QC_summary.csv
%   colour_task_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Accuracy
%   - Hit rate and false-alarm rate
%   - d-prime
%   - K estimate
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
rootDir = ''; % BIDS root directory
outDir  = fullfile(rootDir, 'QC_colour_task');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% Find files
files = dir(fullfile(rootDir, 'sub-*', 'beh', 'sub-*_task-clt_beh.tsv'));

fprintf('Found %d Colour Task files.\n', numel(files));

%% Settings
loads = [2 4 6];

summaryAll = table();

%% ========================================================================
% LOOP SUBJECTS
% ========================================================================

for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    %% Subject ID
    if ismember('participant_id', T.Properties.VariableNames)
        subID = string(T.participant_id(1));
    else
        subID = string(regexp(files(i).name, 'sub-\d+', 'match', 'once'));
    end

    %% Responses
    % Colour Task coding:
    % response = 1 means participant responded "change"
    % response = 0 means participant responded "no change"
    resp = T.response;

    resp_change   = resp == 1;
    resp_nochange = resp == 0;

    %% Ground truth
    % change_present = 1 means change trial
    % change_present = 0 means no-change trial
    isChange   = T.change_present == 1;
    isNoChange = T.change_present == 0;

    %% Correct trials
    correct = T.correct == 1;

    %% RT
    rt = T.rt;
    rt(rt <= 0) = NaN;

    %% ================================================================
    % OVERALL METRICS
    % ================================================================

    nTrials = height(T);

    accuracy = mean(correct, 'omitnan');

    hitRate = mean(resp_change(isChange), 'omitnan');
    faRate  = mean(resp_change(isNoChange), 'omitnan');

    nChange   = sum(isChange);
    nNoChange = sum(isNoChange);

    hits = sum(resp_change & isChange);
    fas  = sum(resp_change & isNoChange);

    %% Log-linear correction for d'
    hitRate_corr = (hits + 0.5) / (nChange + 1);
    faRate_corr  = (fas  + 0.5) / (nNoChange + 1);

    dprime = norminv(hitRate_corr) - norminv(faRate_corr);

    %% Median RT on correct trials
    medianRT = median(rt(correct), 'omitnan');

    %% Create row
    row = table( ...
        subID, ...
        nTrials, ...
        accuracy, ...
        hitRate, ...
        faRate, ...
        dprime, ...
        medianRT, ...
        'VariableNames', ...
        {'participant_id','n_trials','accuracy','hit_rate', ...
         'false_alarm_rate','dprime','median_rt_correct'});

    %% ================================================================
    % LOAD-SPECIFIC METRICS
    % ================================================================

    for L = loads

        idxL = T.set_size == L;

        correctL = correct(idxL);
        rtL      = rt(idxL);

        resp_change_L = resp_change(idxL);

        isChangeL   = isChange(idxL);
        isNoChangeL = isNoChange(idxL);

        accL = mean(correctL, 'omitnan');

        hitRateL = mean(resp_change_L(isChangeL), 'omitnan');
        faRateL  = mean(resp_change_L(isNoChangeL), 'omitnan');

        hitsL = sum(resp_change_L & isChangeL);
        fasL  = sum(resp_change_L & isNoChangeL);

        nChangeL   = sum(isChangeL);
        nNoChangeL = sum(isNoChangeL);

        hitRateL_corr = (hitsL + 0.5) / (nChangeL + 1);
        faRateL_corr  = (fasL  + 0.5) / (nNoChangeL + 1);

        dprimeL = norminv(hitRateL_corr) - norminv(faRateL_corr);

        K = L * (hitRateL - faRateL);

        medRTL = median(rtL(correctL), 'omitnan');

        row.(sprintf('accuracy_load%d',L)) = accL;
        row.(sprintf('hit_rate_load%d',L)) = hitRateL;
        row.(sprintf('false_alarm_rate_load%d',L)) = faRateL;
        row.(sprintf('dprime_load%d',L)) = dprimeL;
        row.(sprintf('K_load%d',L)) = K;
        row.(sprintf('medianRT_load%d',L)) = medRTL;

    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>

end

%% ========================================================================
% QC FLAGS
% ========================================================================

summaryAll.flag_low_accuracy = summaryAll.accuracy < 0.55;
summaryAll.flag_low_dprime   = summaryAll.dprime < 0.5;
summaryAll.flag_fast_rt      = summaryAll.median_rt_correct < 0.2;

summaryAll.flag_any_qc = ...
    summaryAll.flag_low_accuracy | ...
    summaryAll.flag_low_dprime | ...
    summaryAll.flag_fast_rt;

%% ========================================================================
% SAVE TABLES
% ========================================================================

writetable(summaryAll, fullfile(outDir,'colour_task_QC_summary.csv'));
writetable(summaryAll, fullfile(outDir,'colour_task_QC_flags.csv'));

fprintf('\nSaved QC tables in:\n%s\n', outDir);

%% ========================================================================
% FIGURE: d-prime by set size
% ========================================================================

figure('Color','w','Position',[100 100 850 600]);
hold on;

cols = [
    0.20 0.45 0.85;   % blue
    0.35 0.70 0.40;   % green
    0.90 0.35 0.25    % coral
];

for g = 1:numel(loads)

    L = loads(g);

    y = summaryAll.(sprintf('dprime_load%d',L));
    y = y(~isnan(y));

    if numel(unique(y)) > 1
        [f, yi] = ksdensity(y);
        f = f ./ max(f) * 0.28;

        fill([g-f, fliplr(g+f)], ...
             [yi, fliplr(yi)], ...
             cols(g,:), ...
             'FaceAlpha',0.28, ...
             'EdgeColor',cols(g,:), ...
             'LineWidth',2.2);
    else
        % Fallback if all values are identical
        fill([g-0.12 g+0.12 g+0.12 g-0.12], ...
             [y(1)-0.05 y(1)-0.05 y(1)+0.05 y(1)+0.05], ...
             cols(g,:), ...
             'FaceAlpha',0.28, ...
             'EdgeColor',cols(g,:), ...
             'LineWidth',2.2);
    end

    jitter = (rand(size(y))-0.5)*0.18;

    scatter(g+jitter, y, 42, ...
        'MarkerFaceColor',cols(g,:), ...
        'MarkerEdgeColor','k', ...
        'LineWidth',0.6, ...
        'MarkerFaceAlpha',0.75, ...
        'MarkerEdgeAlpha',0.35);

end

yline(0,'--','Chance', ...
    'Color',[0.25 0.25 0.25], ...
    'LineWidth',2.0, ...
    'FontSize',14, ...
    'FontWeight','bold', ...
    'LabelHorizontalAlignment','right', ...
    'LabelVerticalAlignment','bottom');

xlim([0.4 3.6]);
ylim([-5 5]);
yticks([-5:2.5:5])

xticks(1:numel(loads));
xticklabels({'Load 2','Load 4','Load 6'});

ylabel('d''', ...
    'FontSize',16, ...
    'FontWeight','bold');

title('Colour Task sensitivity by memory load', ...
    'FontSize',16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',16, ...
    'FontWeight','bold', ...
    'LineWidth',2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir,'colour_task_dprime_by_load.png'));
saveas(gcf, fullfile(outDir,'colour_task_dprime_by_load.fig'));

%% ========================================================================
% FIGURE: K by set size
% ========================================================================

figure('Color','w','Position',[100 100 850 600]);
hold on;

for g = 1:numel(loads)

    L = loads(g);

    y = summaryAll.(sprintf('K_load%d',L));
    y = y(~isnan(y));

    if numel(unique(y)) > 1
        [f, yi] = ksdensity(y);
        f = f ./ max(f) * 0.28;

        fill([g-f, fliplr(g+f)], ...
             [yi, fliplr(yi)], ...
             cols(g,:), ...
             'FaceAlpha',0.28, ...
             'EdgeColor',cols(g,:), ...
             'LineWidth',2.2);
    end

    jitter = (rand(size(y))-0.5)*0.18;

    scatter(g+jitter, y, 42, ...
        'MarkerFaceColor',cols(g,:), ...
        'MarkerEdgeColor','k', ...
        'LineWidth',0.6, ...
        'MarkerFaceAlpha',0.75, ...
        'MarkerEdgeAlpha',0.35);

end

yline(0,'--', ...
    'Color',[0.25 0.25 0.25], ...
    'LineWidth',2.0);

xlim([0.4 3.6]);

xticks(1:numel(loads));
xticklabels({'Load 2','Load 4','Load 6'});

ylabel('K estimate', ...
    'FontSize',20, ...
    'FontWeight','bold');

title('Colour Task working memory capacity estimate', ...
    'FontSize',24, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',18, ...
    'FontWeight','bold', ...
    'LineWidth',2.2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir,'colour_task_K_by_load.png'));
saveas(gcf, fullfile(outDir,'colour_task_K_by_load.fig'));

%% ========================================================================
% FIGURE: Median RT by set size
% ========================================================================

figure('Color','w','Position',[100 100 850 600]);
hold on;

for g = 1:numel(loads)

    L = loads(g);

    y = summaryAll.(sprintf('medianRT_load%d',L));
    y = y(~isnan(y));

    if numel(unique(y)) > 1
        [f, yi] = ksdensity(y);
        f = f ./ max(f) * 0.28;

        fill([g-f, fliplr(g+f)], ...
             [yi, fliplr(yi)], ...
             cols(g,:), ...
             'FaceAlpha',0.28, ...
             'EdgeColor',cols(g,:), ...
             'LineWidth',2.2);
    end

    jitter = (rand(size(y))-0.5)*0.18;

    scatter(g+jitter, y, 42, ...
        'MarkerFaceColor',cols(g,:), ...
        'MarkerEdgeColor','k', ...
        'LineWidth',0.6, ...
        'MarkerFaceAlpha',0.75, ...
        'MarkerEdgeAlpha',0.35);

end

xlim([0.4 3.6]);

xticks(1:numel(loads));
xticklabels({'Load 2','Load 4','Load 6'});

ylabel('Median RT correct trials (s)', ...
    'FontSize',20, ...
    'FontWeight','bold');

title('Colour Task response time by memory load', ...
    'FontSize',24, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',18, ...
    'FontWeight','bold', ...
    'LineWidth',2.2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir,'colour_task_medianRT_by_load.png'));
saveas(gcf, fullfile(outDir,'colour_task_medianRT_by_load.fig'));

%% ========================================================================
% FIGURE: Accuracy by set size
% ========================================================================

figure('Color','w','Position',[100 100 850 600]);
hold on;

cols = [
    0.20 0.45 0.85;   % blue
    0.35 0.70 0.40;   % green
    0.90 0.35 0.25    % coral
];

for g = 1:numel(loads)

    L = loads(g);

    y = summaryAll.(sprintf('accuracy_load%d',L)) * 100;
    y = y(~isnan(y));

    if numel(unique(y)) > 1
        [f, yi] = ksdensity(y);
        f = f ./ max(f) * 0.28;

        fill([g-f, fliplr(g+f)], ...
             [yi, fliplr(yi)], ...
             cols(g,:), ...
             'FaceAlpha',0.28, ...
             'EdgeColor','none');
    end

    jitter = (rand(size(y))-0.5)*0.18;

    scatter(g+jitter, y, 42, ...
        'MarkerFaceColor',cols(g,:), ...
        'MarkerEdgeColor','k', ...
        'LineWidth',0.6, ...
        'MarkerFaceAlpha',0.75, ...
        'MarkerEdgeAlpha',0.35);
end

yline(50,'--','Chance', ...
    'Color',[0.25 0.25 0.25], ...
    'LineWidth',2.0, ...
    'FontSize',14, ...
    'FontWeight','bold', ...
    'LabelHorizontalAlignment','right', ...
    'LabelVerticalAlignment','bottom');

xlim([0.4 3.6]);
ylim([0 100]);

xticks(1:numel(loads));
xticklabels({'Load 2','Load 4','Load 6'});
yticks(0:25:100);

ylabel('Accuracy (%)', ...
    'FontSize',16, ...
    'FontWeight','bold');

title('Colour Task accuracy by memory load', ...
    'FontSize',16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize',16, ...
    'FontWeight','bold', ...
    'LineWidth',2, ...
    'TickDir','out', ...
    'TickLength',[0.015 0.015], ...
    'Box','off');

saveas(gcf, fullfile(outDir,'colour_task_accuracy_by_load.png'));
saveas(gcf, fullfile(outDir,'colour_task_accuracy_by_load.fig'));

fprintf('\nColour Task QC complete. Outputs saved in:\n%s\n', outDir);
