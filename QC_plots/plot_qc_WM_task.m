%% Colour wheel task QC
% Computes signed and absolute circular recall error for the colour-wheel
% working-memory task and generates participant-level QC summaries.

clear; clc; close all;
rng(1);

%% Paths
rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_workingmemory_colourwheel');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

%% Find files
files = dir(fullfile(rootDir, 'sub-*', 'beh', '*workingmemory*.tsv'));

fprintf('Found %d working-memory files.\n', numel(files));

if isempty(files)
    error('No working-memory TSV files found. Check rootDir and filename pattern.');
end

%% Storage
summaryAll = table();
trialAll   = table();

%% ========================================================================
% Loop through participants
% ========================================================================

for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    %% Check required variables
    requiredVars = {'set_size','reported_color_degree','target_color_degree'};

    missingVars = setdiff(requiredVars, T.Properties.VariableNames);

    if ~isempty(missingVars)
        warning('Skipping %s. Missing variables: %s', ...
            files(i).name, strjoin(missingVars, ', '));
        continue;
    end

    %% Extract variables
    setSize   = T.set_size;
    targetDeg = T.target_color_degree;
    reportDeg = T.reported_color_degree;

    %% Circular recall error
    % Signed error ranges from -180 to +180 degrees
    signedError = mod(reportDeg - targetDeg + 180, 360) - 180;
    absError    = abs(signedError);

    %% Add trial-level QC variables
    T.participant_id   = repmat(string(subID), height(T), 1);
    T.signed_error_deg = signedError;
    T.abs_error_deg    = absError;

    trialAll = [trialAll; T]; %#ok<AGROW>

    %% Participant summary
    row = table();
    row.participant_id    = string(subID);
    row.n_trials          = height(T);
    row.mean_abs_error    = mean(absError, 'omitnan');
    row.median_abs_error  = median(absError, 'omitnan');
    row.sd_signed_error   = std(signedError, 'omitnan');

    %% Load-specific summaries
    for L = [2 4 6]
        idx = setSize == L;

        row.(sprintf('n_trials_set%d', L)) = sum(idx);
        row.(sprintf('mean_abs_error_set%d', L)) = mean(absError(idx), 'omitnan');
        row.(sprintf('median_abs_error_set%d', L)) = median(absError(idx), 'omitnan');
    end

    summaryAll = [summaryAll; row]; %#ok<AGROW>
end

if isempty(summaryAll)
    error('No participants were processed. Check file contents and required variable names.');
end

%% Save QC tables
summaryFile = fullfile(outDir, 'workingmemory_QC_summary.csv');
trialFile   = fullfile(outDir, 'workingmemory_QC_trial_errors.csv');

writetable(summaryAll, summaryFile);
writetable(trialAll, trialFile);

fprintf('\nSaved summary table:\n%s\n', summaryFile);
fprintf('Saved trial-level error table:\n%s\n', trialFile);

%% ========================================================================
% QC flags
% ========================================================================

summaryAll.flag_high_error = summaryAll.mean_abs_error > 90;
summaryAll.flag_low_trials = summaryAll.n_trials < 250;
summaryAll.flag_any_qc = summaryAll.flag_high_error | summaryAll.flag_low_trials;

flagFile = fullfile(outDir, 'workingmemory_QC_flags.csv');
writetable(summaryAll, flagFile);

fprintf('Saved QC flags:\n%s\n', flagFile);

%% ========================================================================
% % QC figures
% ========================================================================

fontSize = 16;
lineWidth = 2;

%% ------------------------------------------------------------------------
% Figure 1: Absolute recall error by set size
% ------------------------------------------------------------------------

figure('Color','w','Position',[100 100 750 520]); hold on;

Y = [summaryAll.mean_abs_error_set2, ...
     summaryAll.mean_abs_error_set4, ...
     summaryAll.mean_abs_error_set6];

cols = [
    0.25 0.45 0.85
    0.35 0.65 0.45
    0.85 0.35 0.25
];

for k = 1:3
    makeViolin(k, Y(:,k), cols(k,:));
end

xlim([0.4 3.6]);
ylim([0 180]);

xticks(1:3);
xticklabels({'Set 2','Set 4','Set 6'});

ylabel('Mean absolute recall error (°)', ...
    'FontSize', fontSize, 'FontWeight','bold');

title('Colour recall error by set size', ...
    'FontSize', fontSize+2, 'FontWeight','bold');

set(gca, ...
    'FontSize', fontSize, ...
    'LineWidth', lineWidth, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'workingmemory_abs_error_by_setsize.png'));
saveas(gcf, fullfile(outDir, 'workingmemory_abs_error_by_setsize.fig'));

%% ------------------------------------------------------------------------
% Figure 2: Overall signed error distribution
% ------------------------------------------------------------------------

figure('Color','w','Position',[100 100 650 500]); hold on;

edges = -180:10:180;

histogram(trialAll.signed_error_deg, edges, ...
    'Normalization','probability', ...
    'FaceColor',[0.45 0.45 0.45], ...
    'EdgeColor','none');

xline(0, '--', 'Target', ...
    'LineWidth', 1.5, ...
    'LabelVerticalAlignment','bottom');

xlabel('Signed recall error (°)', ...
    'FontSize', fontSize, 'FontWeight','bold');

ylabel('Proportion of trials', ...
    'FontSize', fontSize, 'FontWeight','bold');

title('Colour recall error distribution', ...
    'FontSize', fontSize+2, 'FontWeight','bold');

xlim([-180 180]);

set(gca, ...
    'FontSize', fontSize, ...
    'LineWidth', lineWidth, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'workingmemory_signed_error_distribution.png'));
saveas(gcf, fullfile(outDir, 'workingmemory_signed_error_distribution.fig'));

%% ------------------------------------------------------------------------
% Figure 3: Participant-level overall error distribution
% ------------------------------------------------------------------------

figure('Color','w','Position',[100 100 600 500]); hold on;

makeViolin(1, summaryAll.mean_abs_error, [0.45 0.45 0.45]);

xlim([0.5 1.5]);
ylim([0 180]);

xticks(1);
xticklabels({'Overall'});

ylabel('Mean absolute recall error (°)', ...
    'FontSize', fontSize, 'FontWeight','bold');

title('Participant-level recall error', ...
    'FontSize', fontSize+2, 'FontWeight','bold');

set(gca, ...
    'FontSize', fontSize, ...
    'LineWidth', lineWidth, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(outDir, 'workingmemory_overall_abs_error_distribution.png'));
saveas(gcf, fullfile(outDir, 'workingmemory_overall_abs_error_distribution.fig'));

fprintf('\nQC complete. Outputs saved in:\n%s\n', outDir);

%% ========================================================================
% Helper function
% ========================================================================

function makeViolin(xpos, y, col)

    y = y(~isnan(y));

    if isempty(y)
        return;
    end

    if numel(unique(y)) > 1
        [f, yi] = ksdensity(y);
        f = f ./ max(f) * 0.28;

        fill([xpos - f, fliplr(xpos + f)], ...
             [yi, fliplr(yi)], ...
             col, ...
             'FaceAlpha',0.28, ...
             'EdgeColor','none');
    end

    jitter = (rand(size(y)) - 0.5) * 0.18;

    scatter(xpos + jitter, y, 38, ...
        'filled', ...
        'MarkerFaceColor',col, ...
        'MarkerEdgeColor','k', ...
        'MarkerFaceAlpha',0.70, ...
        'MarkerEdgeAlpha',0.25);
end