%% Symmetry Span QC
%
% Computes participant-level QC summaries and plots for the Symmetry Span
% task from BIDS behavioural TSV files.
%
% Input:
%   sub-*/beh/sub-*_task-sym_beh.tsv
%
% Outputs:
%   symmetryspan_QC_summary.csv
%   symmetryspan_QC_flags.csv
%   QC figures saved as PNG and FIG files
%
% Requirements:
%   Statistics and Machine Learning Toolbox

clear; clc; close all;
rng(1);

%% Paths
rootDir = '';  % BIDS root directory
outDir  = fullfile(rootDir, 'QC_symmetry_span');

if ~exist(outDir, 'dir')
    mkdir(outDir);
end

files = dir(fullfile(rootDir, 'sub-*', 'beh', 'sub-*_task-sym_beh.tsv'));

fprintf('Found %d Symmetry Span BIDS files.\n', numel(files));

%% Storage
summaryAll = table();

%% ------------------------------------------------------------------------
% Loop through participants
% -------------------------------------------------------------------------
for i = 1:numel(files)

    filePath = fullfile(files(i).folder, files(i).name);
    fprintf('Processing %s\n', files(i).name);

    T = readtable(filePath, ...
        'FileType','text', ...
        'Delimiter','\t', ...
        'VariableNamingRule','preserve');

    subID = regexp(files(i).name, 'sub-\d+', 'match', 'once');

    % Convert string columns safely
    trialType = string(T.trial_type);

    %% Memory-set rows
    isSet = trialType == "square_feedback";

    %% Symmetry-response rows
    isSym = trialType == "solve_symmetry";

    %% Participant-level final outcomes
    final_sspan = getFinalValue(T.final_sspan);
    final_total_correct_squares = getFinalValue(T.final_total_correct_squares);
    final_total_recalled_sets = getFinalValue(T.final_total_recalled_sets);
    final_symmetry_accuracy = getFinalValue(T.final_symmetry_accuracy);

    %% Memory-set-level outcomes
    set_sizes       = toNum(T.set_size(isSet));
    correct_squares = toNum(T.correct_squares(isSet));
    set_correct     = toNum(T.set_correct(isSet));

    prop_correct_squares = correct_squares ./ set_sizes;

    %% Symmetry judgment outcomes
    sym_correct = toNum(T.symmetry_correct(isSym));

    % New BIDS files store response_time in seconds
    sym_rt_sec = toNum(T.response_time(isSym));

    % Remove non-valid RTs
    sym_rt_sec(sym_rt_sec <= 0) = NaN;

    median_sym_rt = median(sym_rt_sec, 'omitnan');
    mean_sym_rt   = mean(sym_rt_sec, 'omitnan');

    % Also keep milliseconds for plotting/readability
    median_sym_rt_ms = median_sym_rt * 1000;
    mean_sym_rt_ms   = mean_sym_rt * 1000;

    %% Set-size-specific memory performance
    acc_by_setsize = nan(1, 5);
    prop_by_setsize = nan(1, 5);

    for L = 1:5
        idxL = set_sizes == L;

        if any(idxL)
            acc_by_setsize(L) = mean(set_correct(idxL), 'omitnan');
            prop_by_setsize(L) = mean(prop_correct_squares(idxL), 'omitnan');
        end
    end

    %% Store summary row
    row = table( ...
        string(subID), ...
        height(T), ...
        sum(isSet), ...
        sum(isSym), ...
        final_sspan, ...
        final_total_correct_squares, ...
        final_total_recalled_sets, ...
        final_symmetry_accuracy, ...
        median_sym_rt_ms, ...
        mean_sym_rt_ms, ...
        acc_by_setsize(2), ...
        acc_by_setsize(3), ...
        acc_by_setsize(4), ...
        acc_by_setsize(5), ...
        prop_by_setsize(2), ...
        prop_by_setsize(3), ...
        prop_by_setsize(4), ...
        prop_by_setsize(5), ...
        'VariableNames', { ...
        'participant_id', ...
        'n_rows', ...
        'n_memory_sets', ...
        'n_symmetry_trials', ...
        'final_sspan', ...
        'final_total_correct_squares', ...
        'final_total_recalled_sets', ...
        'final_symmetry_accuracy', ...
        'median_symmetry_rt_ms', ...
        'mean_symmetry_rt_ms', ...
        'set_accuracy_size2', ...
        'set_accuracy_size3', ...
        'set_accuracy_size4', ...
        'set_accuracy_size5', ...
        'prop_correct_squares_size2', ...
        'prop_correct_squares_size3', ...
        'prop_correct_squares_size4', ...
        'prop_correct_squares_size5'});

    summaryAll = [summaryAll; row];
end

%% Save summary
summaryFile = fullfile(outDir, 'symmetryspan_QC_summary.csv');
writetable(summaryAll, summaryFile);
fprintf('\nSaved QC summary:\n%s\n', summaryFile);

%% ------------------------------------------------------------------------
% QC flags
% -------------------------------------------------------------------------
summaryAll.flag_low_sspan = summaryAll.final_sspan < 5;
summaryAll.flag_low_symmetry_accuracy = summaryAll.final_symmetry_accuracy < 0.80;
summaryAll.flag_fast_symmetry_rt = summaryAll.median_symmetry_rt < 300;
summaryAll.flag_any_qc = summaryAll.flag_low_sspan | ...
    summaryAll.flag_low_symmetry_accuracy | ...
    summaryAll.flag_fast_symmetry_rt;

disp(summaryAll(summaryAll.flag_any_qc == 1, :));

%% ========================================================================
% QC figures
% ========================================================================

% Style
fontSize = 16;
lineWidth = 2;

%% Figure 1: final SSPAN distribution
figure('Color','w','Position',[100 100 600 500]); hold on;

x = summaryAll.final_sspan;
makeViolin(1, x, [0.25 0.45 0.85]);

xlim([0.5 1.5]);
xticks(1);
xticklabels({'SSPAN'});
ylabel('Final SSPAN score','FontSize',fontSize,'FontWeight','bold');
title('Symmetry Span performance','FontSize',fontSize+2,'FontWeight','bold');
set(gca,'FontSize',fontSize,'LineWidth',lineWidth,'TickDir','out','Box','off');

saveas(gcf, fullfile(outDir,'symmetryspan_final_sspan_distribution.png'));
saveas(gcf, fullfile(outDir,'symmetryspan_final_sspan_distribution.fig'));

%% Figure 2: symmetry accuracy distribution
figure('Color','w','Position',[100 100 600 500]); hold on;

x = summaryAll.final_symmetry_accuracy * 100;
makeViolin(1, x, [0.85 0.35 0.25]);

yline(80,'--','80% QC threshold','LineWidth',1.5);

xlim([0.5 1.5]);
ylim([0 105]);
xticks(1);
xticklabels({'Symmetry accuracy'});
ylabel('Accuracy (%)','FontSize',fontSize,'FontWeight','bold');
title('Symmetry judgement accuracy','FontSize',fontSize+2,'FontWeight','bold');
set(gca,'FontSize',fontSize,'LineWidth',lineWidth,'TickDir','out','Box','off');

saveas(gcf, fullfile(outDir,'symmetryspan_symmetry_accuracy_distribution.png'));
saveas(gcf, fullfile(outDir,'symmetryspan_symmetry_accuracy_distribution.fig'));

%% Figure 3: symmetry RT distribution
figure('Color','w','Position',[100 100 600 500]); hold on;

x = summaryAll.median_symmetry_rt_ms;
makeViolin(1, x, [0.35 0.65 0.45]);

xlim([0.5 1.5]);
xticks(1);
xticklabels({'Median RT'});
ylabel('Median symmetry RT (ms)','FontSize',fontSize,'FontWeight','bold');
title('Symmetry judgement response time','FontSize',fontSize+2,'FontWeight','bold');
set(gca,'FontSize',fontSize,'LineWidth',lineWidth,'TickDir','out','Box','off');

saveas(gcf, fullfile(outDir,'symmetryspan_symmetry_RT_distribution.png'));
saveas(gcf, fullfile(outDir,'symmetryspan_symmetry_RT_distribution.fig'));

%% Figure 4: memory performance by set size
figure('Color','w','Position',[100 100 750 520]); hold on;

Y = [summaryAll.prop_correct_squares_size2, ...
    summaryAll.prop_correct_squares_size3, ...
    summaryAll.prop_correct_squares_size4, ...
    summaryAll.prop_correct_squares_size5] * 100;

cols = [
    0.25 0.45 0.85
    0.35 0.65 0.45
    0.90 0.60 0.20
    0.85 0.35 0.25
    ];

for k = 1:4
    makeViolin(k, Y(:,k), cols(k,:));
end

xlim([0.4 4.6]);
ylim([0 105]);
xticks(1:4);
xticklabels({'Set 2','Set 3','Set 4','Set 5'});
ylabel('Correct locations (%)','FontSize',fontSize,'FontWeight','bold');
title('Spatial recall performance by set size','FontSize',fontSize+2,'FontWeight','bold');
set(gca,'FontSize',fontSize,'LineWidth',lineWidth,'TickDir','out','Box','off');

saveas(gcf, fullfile(outDir,'symmetryspan_correct_locations_by_setsize.png'));
saveas(gcf, fullfile(outDir,'symmetryspan_correct_locations_by_setsize.fig'));
%% Helpers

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
function x = toNum(x)

if isnumeric(x)
    return;
end

if iscell(x)
    x = string(x);
elseif ischar(x)
    x = string(x);
end

x = string(x);

x(ismissing(x)) = "NaN";
x(x == "n/a") = "NaN";
x(x == "NA") = "NaN";
x(x == "") = "NaN";
x(x == "nan") = "NaN";
x(x == "NaN") = "NaN";

x = str2double(x);
end

function v = getFinalValue(x)

x = toNum(x);
x = x(~isnan(x));

if isempty(x)
    v = NaN;
else
    v = x(end);
end
end