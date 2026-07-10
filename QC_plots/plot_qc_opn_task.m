%% Operation Span Task QC
%
% Computes participant-level behavioural QC summaries and plots for the
% Operation Span Task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-opn_beh.tsv
%
% Outputs:
%   operation_span_QC_summary.csv
%   operation_span_QC_trial_level.csv
%   operation_span_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Measures:
%   - Partial-credit recall score
%   - Items recalled in correct serial position
%   - Load-specific recall performance
%   - Recall omission rate
%   - Math distractor accuracy
%   - QC flags
%
% Requirements:
%   Statistics and Machine Learning Toolbox
%% ========================================================================

clearvars; clc; close all;
rng(1);
%% Paths
rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_operation_span');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

files = dir(fullfile(rootDir, 'sub-*', 'beh', 'sub-*_task-opn_beh.tsv'));
fprintf('Found %d Operation Span files.\n', numel(files));

loads = 2:7;

summaryAll = table();
trialAll   = table();

%% ========================================================================
% Loop through participants
%% ========================================================================

for f = 1:numel(files)

    filePath = fullfile(files(f).folder, files(f).name);
    fprintf('Processing %s\n', files(f).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    subID = regexp(files(f).name, 'sub-\d+', 'match', 'once');

    phase = lower(string(T.phase));
    load  = T.load;

    %% --------------------------------------------------------------------
    % Reconstruct memory trials
    %% --------------------------------------------------------------------

    memoryTrials = table();

    trialNum = 0;
    currentLetters = strings(0,1);
    currentRecall  = "";
    currentLoad    = NaN;
    recallRTs      = [];
    inTrial = false;

    for r = 1:height(T)

        ph = phase(r);

        if ph == "show_letter"

            if ~inTrial
                trialNum = trialNum + 1;
                currentLetters = strings(0,1);
                currentRecall  = "";
                currentLoad    = load(r);
                recallRTs      = [];
                inTrial = true;
            end

            currentLetters(end+1,1) = string(T.letter_shown(r));

        elseif ph == "recall_letter"

            currentRecall = string(T.recalled_letters(r));

            if ismember('rt', T.Properties.VariableNames)
                recallRTs(end+1,1) = T.rt(r);
            end

        elseif ph == "letter_feedback"

            if inTrial

                trueSeq = strjoin(currentLetters, '');
                trueSeq = upper(erase(string(trueSeq), " "));

                recalledSeq = upper(erase(string(currentRecall), " "));

                if ismissing(recalledSeq) || recalledSeq == "0" || recalledSeq == "NaN"
                    recalledSeq = "";
                end

                nTrue = strlength(trueSeq);
                nRec  = strlength(recalledSeq);

                nCompare = min(nTrue, nRec);
                nCorrectPos = 0;

                for k = 1:nCompare
                    if extractBetween(trueSeq,k,k) == extractBetween(recalledSeq,k,k)
                        nCorrectPos = nCorrectPos + 1;
                    end
                end

                partialScore = nCorrectPos / nTrue;
                omission = double(nRec == 0);
                recallRT = median(recallRTs, 'omitnan');

                newRow = table( ...
                    string(subID), ...
                    trialNum, ...
                    currentLoad, ...
                    string(trueSeq), ...
                    string(recalledSeq), ...
                    nTrue, ...
                    nRec, ...
                    nCorrectPos, ...
                    partialScore, ...
                    omission, ...
                    recallRT, ...
                    'VariableNames', { ...
                    'participant_id', ...
                    'trial', ...
                    'load', ...
                    'true_sequence', ...
                    'recalled_sequence', ...
                    'sequence_length', ...
                    'recalled_length', ...
                    'n_correct_position', ...
                    'partial_credit', ...
                    'omission', ...
                    'median_recall_rt'});

                memoryTrials = [memoryTrials; newRow]; %#ok<AGROW>
                inTrial = false;
            end
        end
    end

    %% --------------------------------------------------------------------
    % Math distractor performance
    %% --------------------------------------------------------------------

    isMath = phase == "solve_math";

    if any(isMath)
        mathAcc = mean(T.accuracy(isMath), 'omitnan');
        mathRT  = median(T.rt(isMath), 'omitnan');
        nMath   = sum(isMath);
    else
        mathAcc = NaN;
        mathRT  = NaN;
        nMath   = 0;
    end

    %% --------------------------------------------------------------------
    % Participant summary
    %% --------------------------------------------------------------------

    recallOverall   = mean(memoryTrials.partial_credit, 'omitnan');
    omissionOverall = mean(memoryTrials.omission, 'omitnan');
    meanItemsCorrectOverall = mean(memoryTrials.n_correct_position, 'omitnan');
    medianRecallRT  = median(memoryTrials.median_recall_rt, 'omitnan');

    row = table( ...
        string(subID), ...
        height(memoryTrials), ...
        nMath, ...
        recallOverall, ...
        omissionOverall, ...
        meanItemsCorrectOverall, ...
        mathAcc, ...
        mathRT, ...
        medianRecallRT, ...
        'VariableNames', { ...
        'participant_id', ...
        'n_memory_trials', ...
        'n_math_trials', ...
        'partial_credit_overall', ...
        'recall_omission_rate', ...
        'mean_items_correct_overall', ...
        'math_accuracy', ...
        'median_math_rt_ms', ...
        'median_recall_rt_ms'});

    %% Load-specific metrics
    for L = loads

        idxL = memoryTrials.load == L;

        meanItems = mean(memoryTrials.n_correct_position(idxL), 'omitnan');

        row.(sprintf('items_correct_load%d', L)) = meanItems;

        row.(sprintf('norm_recall_load%d', L)) = meanItems ./ L;

        row.(sprintf('partial_credit_load%d', L)) = ...
            mean(memoryTrials.partial_credit(idxL), 'omitnan');

        row.(sprintf('omission_load%d', L)) = ...
            mean(memoryTrials.omission(idxL), 'omitnan');

        row.(sprintf('n_trials_load%d', L)) = ...
            sum(idxL);
    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>
    trialAll   = [trialAll; memoryTrials]; %#ok<AGROW>
end

%% ========================================================================
% QC flags
%% ========================================================================

summaryAll.flag_low_memory    = summaryAll.partial_credit_overall < 0.40;
summaryAll.flag_low_math      = summaryAll.math_accuracy < 0.60;
summaryAll.flag_high_omission = summaryAll.recall_omission_rate > 0.30;
summaryAll.flag_few_trials    = summaryAll.n_memory_trials < 10;

summaryAll.flag_any_qc = summaryAll.flag_low_memory | ...
                         summaryAll.flag_low_math | ...
                         summaryAll.flag_high_omission | ...
                         summaryAll.flag_few_trials;

%% ========================================================================
% Save outputs
%% ========================================================================

summaryFile = fullfile(outDir, 'operation_span_QC_summary.csv');
trialFile   = fullfile(outDir, 'operation_span_QC_trial_level.csv');
flagFile    = fullfile(outDir, 'operation_span_QC_flags.csv');

writetable(summaryAll, summaryFile);
writetable(trialAll, trialFile);
writetable(summaryAll, flagFile);

fprintf('\nSaved:\n%s\n%s\n%s\n', summaryFile, trialFile, flagFile);

%% ========================================================================
% FIGURE 1: Normalised recall by load
%% ========================================================================

plotViolinByLoad(summaryAll, loads, 'norm_recall_load', ...
    'Proportion of items correctly recalled', ...
    'Operation Span normalised recall by load', ...
    [0 1.05], ...
    outDir, ...
    'operation_span_normalised_recall_by_load');

%% ========================================================================
% FIGURE 2: Items recalled by load
%% ========================================================================

plotViolinByLoad(summaryAll, loads, 'items_correct_load', ...
    'Mean items recalled in correct serial position', ...
    'Operation Span items recalled by load', ...
    [], ...
    outDir, ...
    'operation_span_items_recalled_by_load');

%% ========================================================================
% FIGURE 3: Math accuracy distribution
%% ========================================================================

figure('Color','w','Position',[100 100 600 550]);
hold on;

y = summaryAll.math_accuracy;
y = y(~isnan(y));

col = [0.25 0.55 0.35];

if ~isempty(y)

    [fDensity, yi] = ksdensity(y);
    fDensity = fDensity ./ max(fDensity) * 0.28;

    fill([1-fDensity, fliplr(1+fDensity)], ...
         [yi, fliplr(yi)], ...
         col, ...
         'FaceAlpha', 0.30, ...
         'EdgeColor', col, ...
         'LineWidth', 2.2);

    jitter = (rand(size(y)) - 0.5) * 0.18;

    scatter(1 + jitter, y, 42, ...
        'MarkerFaceColor', col, ...
        'MarkerEdgeColor', 'k', ...
        'LineWidth', 0.6, ...
        'MarkerFaceAlpha', 0.75, ...
        'MarkerEdgeAlpha', 0.35);
end

yline(0.5, '--', 'Chance', ...
    'Color', [0.25 0.25 0.25], ...
    'LineWidth', 2.0, ...
    'FontSize', 12, ...
    'FontWeight','bold', ...
    'LabelHorizontalAlignment','right', ...
    'LabelVerticalAlignment','bottom');

ylim([0 1.05]);
xlim([0.4 1.6]);

xticks(1);
xticklabels({'Math verification'});

ylabel('Accuracy', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title('Operation Span math distractor accuracy', ...
    'FontSize', 18, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 14, ...
    'FontWeight','bold', ...
    'LineWidth', 2.0, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'operation_span_math_accuracy.png'));
saveas(gcf, fullfile(outDir, 'operation_span_math_accuracy.fig'));

fprintf('\nOperation Span QC complete. Outputs saved in:\n%s\n', outDir);

%% ========================================================================
% Helper function: violin plot by load
%% ========================================================================

function plotViolinByLoad(summaryAll, loads, prefix, yLabelText, titleText, yLimits, outDir, fileBase)

    figure('Color','w','Position',[100 100 1050 600]);
    hold on;

    cols = [
        0.12 0.47 0.71
        1.00 0.50 0.05
        0.17 0.63 0.17
        0.84 0.15 0.16
        0.58 0.40 0.74
        0.55 0.34 0.29
    ];

    for i = 1:numel(loads)

        L = loads(i);
        colName = sprintf('%s%d', prefix, L);

        if ~ismember(colName, summaryAll.Properties.VariableNames)
            continue
        end

        y = summaryAll.(colName);
        y = y(~isnan(y));

        if isempty(y)
            continue
        end

        if numel(unique(y)) > 1 && numel(y) > 2
            [fDensity, yi] = ksdensity(y);
            fDensity = fDensity ./ max(fDensity) * 0.28;

            fill([i-fDensity, fliplr(i+fDensity)], ...
                 [yi, fliplr(yi)], ...
                 cols(i,:), ...
                 'FaceAlpha', 0.30, ...
                 'EdgeColor', cols(i,:), ...
                 'LineWidth', 2.2);
        end

        jitter = (rand(size(y)) - 0.5) * 0.18;

        scatter(i + jitter, y, 42, ...
            'MarkerFaceColor', cols(i,:), ...
            'MarkerEdgeColor', 'k', ...
            'LineWidth', 0.6, ...
            'MarkerFaceAlpha', 0.75, ...
            'MarkerEdgeAlpha', 0.35);
    end

    xlim([0.4 numel(loads)+0.6]);

    if ~isempty(yLimits)
        ylim(yLimits);
    end

    xticks(1:numel(loads));
    xticklabels(compose('Load %d', loads));

    ylabel(yLabelText, ...
        'FontSize', 16, ...
        'FontWeight','bold');

    title(titleText, ...
        'FontSize', 18, ...
        'FontWeight','bold');

    set(gca, ...
        'FontSize', 14, ...
        'FontWeight','bold', ...
        'LineWidth', 2.0, ...
        'TickDir','out', ...
        'Box','off');

    saveas(gcf, fullfile(outDir, [fileBase '.png']));
    saveas(gcf, fullfile(outDir, [fileBase '.fig']));
end