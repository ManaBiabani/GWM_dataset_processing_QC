%% Colour Wheel ERP QC
%
% Computes participant-level ERPs for the Colour Wheel working-memory task
% from cleaned EEGLAB .set files and plots grand-average ERPs by memory load.
%
% Input:
%   Cleaned task EEG .set files
%
% Outputs:
%   grandAverage_Load2_Load4_Load6_fromSET.mat
%   ERP_Loads_F3_FC1_P3_ShadedSEM_fromSET.png/.fig/.pdf
%   QC_TaskEEG_ChannelParticipant_RMS.png/.fig/.pdf
%
% Measures:
%   - Load-specific ERPs for Loads 2, 4, and 6
%   - Shaded SEM grand-average ERP plots
%   - Channel × participant RMS amplitude heatmap
%
% Trigger mapping:
%   Load 2 stimulus onset = 21
%   Load 4 stimulus onset = 41
%   Load 6 stimulus onset = 61
%
% Note:
%   Slow-wave window from previous analysis script: 650–1450 ms.
%
% Requirements:
%   EEGLAB
%   Signal Processing Toolbox

clearvars; clc; close all;
%% ---------------- USER SETTINGS ----------------
dataDir = '';  % folder containing cleaned task EEG .set files
saveDir = fullfile(dataDir, 'ERP_LoadPlots');
eeglabPath = '';  % EEGLAB folder

if ~exist(saveDir, 'dir')
    mkdir(saveDir);
end

% Use stimulus/memory-array onset for plotting like the example figure
loadTriggers.L02 = {'21'};
loadTriggers.L04 = {'41'};
loadTriggers.L06 = {'61'};

loadNames  = {'L02','L04','L06'};
loadLabels = {'Load 2','Load 4','Load 6'};

electrodesToPlot = {'F3','FC1','P3'};

epochWindowMs    = [-200 1500];
baselineWindowMs = [-200 0];

targetFs = 1000;

xLimits = [-100 1500];
yLimits = [-7 7];

stimWindow = [0 500];
slowWaveWindow = [650 1450];

smoothWindowMs = 8;

%% ---------------- COLOURS ----------------
plotColors = [
    0.00 0.45 0.74   % Load 2
    0.85 0.33 0.10   % Load 4
    0.49 0.18 0.56   % Load 6
    ];

stimBarColor = [0.20 0.55 0.85];
slowBarColor = [0.90 0.10 0.55];

lineWidth  = 2.2;
shadeAlpha = 0.22;

%% ---------------- START EEGLAB ----------------
addpath(genpath(eeglabPath));
[ALLEEG, EEG, CURRENTSET, ALLCOM] = eeglab;
files = dir(fullfile(dataDir, '*.set'));

if isempty(files)
    error('No .set files found in %s', dataDir);
end

fprintf('Found %d EEG files.\n', numel(files));

%% ---------------- FIRST PASS: FIND COMMON TIME VECTOR ----------------
templateDone = false;

grandAverage = struct();
subjectIDs = strings(numel(files),1);

%% ---------------- LOOP THROUGH SUBJECTS ----------------
for s = 1:numel(files)

    fprintf('\nProcessing subject %d/%d: %s\n', ...
        s, numel(files), files(s).name);

    EEG = pop_loadset('filename', files(s).name, 'filepath', dataDir);
    EEG = eeg_checkset(EEG);

    subjectIDs(s) = erase(files(s).name, '.set');

    % Convert event types to strings
    for ev = 1:numel(EEG.event)
        if isnumeric(EEG.event(ev).type)
            EEG.event(ev).type = num2str(EEG.event(ev).type);
        end
    end

    % Resample to common sampling rate
    if EEG.srate ~= targetFs
        fprintf('  Resampling %.1f Hz to %.1f Hz\n', EEG.srate, targetFs);
        EEG = pop_resample(EEG, targetFs);
        EEG = eeg_checkset(EEG);

        for ev = 1:numel(EEG.event)
            if isnumeric(EEG.event(ev).type)
                EEG.event(ev).type = num2str(EEG.event(ev).type);
            end
        end
    end
    EEG = pop_reref(EEG, []);
    EEG = eeg_checkset(EEG);

    chanLabels = {EEG.chanlocs.labels};

    for li = 1:numel(loadNames)

        thisLoad = loadNames{li};
        thisTrig = loadTriggers.(thisLoad);

        fprintf('  Epoching %s using trigger %s\n', thisLoad, thisTrig{1});

        try
            EEG_ep = pop_epoch(EEG, thisTrig, epochWindowMs/1000, ...
                'epochinfo', 'yes');
        catch
            warning('Could not epoch %s for %s', thisLoad, files(s).name);
            continue;
        end

        if EEG_ep.trials == 0
            warning('No epochs found for %s in %s', thisLoad, files(s).name);
            continue;
        end

        EEG_ep = pop_rmbase(EEG_ep, baselineWindowMs);

        if ~templateDone
            time = EEG_ep.times;
            nChan = EEG_ep.nbchan;
            nTime = EEG_ep.pnts;

            for lj = 1:numel(loadNames)
                grandAverage.(loadNames{lj}).individual = nan(numel(files), nChan, nTime);
                grandAverage.(loadNames{lj}).label = chanLabels;
                grandAverage.(loadNames{lj}).time = time / 1000;
            end

            templateDone = true;
        end

        % Safety check
        if EEG_ep.pnts ~= nTime
            warning('Time dimension mismatch in %s %s. Skipping.', ...
                files(s).name, thisLoad);
            continue;
        end

        % Average across trials: channels x time
        subjERP = mean(EEG_ep.data, 3, 'omitnan');

        % Store subject ERP
        grandAverage.(thisLoad).individual(s,:,:) = subjERP;

    end
end

%% ---------------- SAVE GRANDAVERAGE-LIKE STRUCTURE ----------------
save(fullfile(saveDir, 'grandAverage_Load2_Load4_Load6_fromSET.mat'), ...
    'grandAverage', 'subjectIDs', 'loadTriggers', ...
    'epochWindowMs', 'baselineWindowMs', 'targetFs', 'time');

%% ---------------- PLOT F3, FC1, P3 ----------------
f = figure('Color','w','Position',[100 100 1350 420]);

for ei = 1:numel(electrodesToPlot)

    elecName = electrodesToPlot{ei};

    subplot(1, numel(electrodesToPlot), ei);
    hold on;

    h = gobjects(numel(loadNames),1);

    for li = 1:numel(loadNames)

        thisLoad = loadNames{li};

        labels = grandAverage.(thisLoad).label;
        elecIdx = find(strcmpi(labels, elecName));

        if isempty(elecIdx)
            error('Electrode %s not found.', elecName);
        end

        dataIn = squeeze(grandAverage.(thisLoad).individual(:, elecIdx, :));

        validSubjects = ~all(isnan(dataIn),2);
        dataIn = dataIn(validSubjects,:);

        % Smooth each subject mildly before group statistics
        smoothSamples = round(smoothWindowMs / mean(diff(time)));
        if smoothSamples < 1
            smoothSamples = 1;
        end

        dataIn = smoothdata(dataIn, 2, 'gaussian', smoothSamples);

        dataMean = mean(dataIn, 1, 'omitnan');
        dataSEM  = std(dataIn, 0, 1, 'omitnan') ./ sqrt(size(dataIn,1));

        upperBound = dataMean + dataSEM;
        lowerBound = dataMean - dataSEM;

        thisColor = plotColors(li,:);

        fill([time fliplr(time)], ...
            [lowerBound fliplr(upperBound)], ...
            thisColor, ...
            'FaceAlpha', shadeAlpha, ...
            'EdgeColor', 'none');

        h(li) = plot(time, dataMean, ...
            'Color', thisColor, ...
            'LineWidth', lineWidth);

    end

    %% Timing bars
    % yBar = yLimits(1) + 0.04 * range(yLimits);
    %
    % plot(stimWindow, [yBar yBar], ...
    %     'Color', stimBarColor, ...
    %     'LineWidth', 4);
    %
    % plot(slowWaveWindow, [yBar yBar], ...
    %     'Color', slowBarColor, ...
    %     'LineWidth', 4);

    %% Axis lines
    xline(0, '--k', 'LineWidth', 1.0);
    yline(0, '-', 'Color', [0.45 0.45 0.45], 'LineWidth', 1.0);

    %% Style
    title(elecName, 'FontSize', 16, 'FontWeight','bold');

    xlabel('Time (ms)', 'FontSize', 13, 'FontWeight','bold');

    if ei == 1
        ylabel('Amplitude (\muV)', 'FontSize', 13, 'FontWeight','bold');
    end

    xlim(xLimits);
    ylim(yLimits);
    yticks([-7:3.5:7])

    set(gca, ...
        'FontSize', 12, ...
        'LineWidth', 1.4, ...
        'TickDir','out', ...
        'Box','off', ...
        'Layer','top');

    grid off;
    set(gca, 'GridAlpha', 0.08);

    if ei == numel(electrodesToPlot)
        legend(h, loadLabels, ...
            'Location','southeast', ...
            'Box','off', ...
            'FontSize', 11);
    end

end

sgtitle('Colour working memory ERPs by load', ...
    'FontSize', 18, ...
    'FontWeight','bold');

%% ---------------- SAVE FIGURE ----------------
saveas(f, fullfile(saveDir, 'ERP_Loads_F3_FC1_P3_ShadedSEM_fromSET.png'));
saveas(f, fullfile(saveDir, 'ERP_Loads_F3_FC1_P3_ShadedSEM_fromSET.fig'));

print(f, fullfile(saveDir, 'ERP_Loads_F3_FC1_P3_ShadedSEM_fromSET.pdf'), ...
    '-dpdf', '-painters', '-bestfit');

fprintf('\nDone. Grand-average structure and plots saved in:\n%s\n', saveDir);


%% ========================================================================
% QC: Channel × Participant amplitude heatmap (task EEG)
%% ========================================================================

fprintf('\nComputing channel × participant QC heatmap...\n');

% Combine all loads to get robust estimate
allDataCombined = [];

for li = 1:numel(loadNames)

    thisLoad = loadNames{li};
    data = grandAverage.(thisLoad).individual; % subj × chan × time

    if isempty(allDataCombined)
        allDataCombined = data;
    else
        allDataCombined = cat(3, allDataCombined, data); % concatenate in time
    end
end

% Now compute RMS amplitude per subject × channel
[nSub, nChan, ~] = size(allDataCombined);

rmsAmplitude = nan(nSub, nChan);

for s = 1:nSub
    for ch = 1:nChan

        ts = squeeze(allDataCombined(s, ch, :));

        if all(isnan(ts))
            continue;
        end

        rmsAmplitude(s, ch) = sqrt(mean(ts.^2, 'omitnan'));

    end
end

%% ---------------- PLOT HEATMAP ----------------

figure('Color','w','Position',[200 200 1100 700]);

imagesc(rmsAmplitude');
axis tight;

xlabel('Participant', ...
    'FontSize', 18, ...
    'FontWeight','bold');

ylabel('Channel', ...
    'FontSize', 18, ...
    'FontWeight','bold');

title('Task EEG channel-level amplitude QC (RMS)', ...
    'FontSize', 20, ...
    'FontWeight','bold');

% Channel labels
yticks(1:nChan);
yticklabels(grandAverage.(loadNames{1}).label);

colormap(parula);

cb = colorbar;
ylabel(cb, 'RMS amplitude (\muV)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 11, ...
    'FontWeight','bold', ...
    'LineWidth', 1.5, ...
    'TickDir','out', ...
    'Box','off');

%% Optional: clip extreme values for cleaner visualization
caxis([0 prctile(rmsAmplitude(:), 95)]);

%% ---------------- SAVE ----------------

saveas(gcf, fullfile(saveDir, 'QC_TaskEEG_ChannelParticipant_RMS.png'));
saveas(gcf, fullfile(saveDir, 'QC_TaskEEG_ChannelParticipant_RMS.fig'));

print(gcf, ...
    fullfile(saveDir, 'QC_TaskEEG_ChannelParticipant_RMS.pdf'), ...
    '-dpdf', '-painters', '-bestfit');

fprintf('QC heatmap saved.\n');