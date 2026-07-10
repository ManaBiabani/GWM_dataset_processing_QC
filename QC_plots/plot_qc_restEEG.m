%% Resting-state EEG QC
%
% Computes resting-state EEG quality-control summaries and figures from
% cleaned EEGLAB .set files.
%
% Outputs:
%   RestEEG_QC_allPSD_alpha.mat
%   RestEEG_LogPowerSpectrum.png/.fig/.pdf
%   RestEEG_AlphaTopography.png/.fig/.pdf
%   RestEEG_ChannelParticipantHeatmap.png/.fig/.pdf
%
% Notes:
%   This script does not apply additional re-referencing. It uses the
%   reference scheme already present in the input EEGLAB files.
%
% Requirements:
%   EEGLAB
%   Signal Processing Toolbox
%% ========================================================================

clearvars; clc; close all;

%% ---------------- USER SETTINGS ----------------
dataDir    = '';  % folder containing cleaned resting EEG .set files
eeglabPath = '';  % EEGLAB installation folder

saveDir = fullfile(dataDir, 'RestEEG_QC');

if ~exist(saveDir, 'dir')
    mkdir(saveDir);
end

freqRange  = [1 45];
alphaRange = [8 12];

windowSec = 2;
overlapPct = 50;
nfftFactor = 4;
smoothWindowHz = 1.2;

%% ---------------- INITIALISE EEGLAB ----------------
eeglab;

files = dir(fullfile(dataDir, '*.set'));
nSub = numel(files);

if nSub == 0
    error('No .set files found in %s', dataDir);
end

fprintf('Found %d resting-state EEG files.\n', nSub);

%% ---------------- INITIALISE OUTPUTS ----------------
allPowerAllChan = [];
allAlphaPower   = [];
subjectIDs      = strings(nSub,1);
chanLabelsRef   = [];

%% ========================================================================
% COMPUTE PSD PER SUBJECT / CHANNEL
%% ========================================================================

for s = 1:nSub

    fprintf('Processing %d/%d: %s\n', s, nSub, files(s).name);

    EEG = pop_loadset('filename', files(s).name, 'filepath', dataDir);
    EEG = eeg_checkset(EEG);

    subjectIDs(s) = erase(files(s).name, '.set');

    fs = EEG.srate;
    chanLabels = {EEG.chanlocs.labels};

    if s == 1
        chanLabelsRef = chanLabels;
    end

    data = double(EEG.data);

    % Remove DC offset
    data = data - mean(data, 2, 'omitnan');

    %% Welch PSD
    winLength = round(windowSec * fs);
    win       = hamming(winLength);
    noverlap  = round(winLength * overlapPct / 100);
    nfft      = 2^nextpow2(winLength * nfftFactor);

    psdChan = nan(size(data,1), nfft/2 + 1);

    for ch = 1:size(data,1)
        [pxx, f] = pwelch(data(ch,:), win, noverlap, nfft, fs);
        psdChan(ch,:) = pxx;
    end

    %% Store power in dB
    allPowerAllChan(s,:,:) = 10 * log10(psdChan);

    %% Alpha power per channel
    alphaMask = f >= alphaRange(1) & f <= alphaRange(2);
    allAlphaPower(s,:) = mean(10 * log10(psdChan(:,alphaMask)), 2, 'omitnan');

end

%% Save QC files
matFile = fullfile(saveDir, 'RestEEG_QC_allPSD_alpha_RELAXcleaned_avgRef.mat');

save(matFile, ...
    'allPowerAllChan', ...
    'allAlphaPower', ...
    'f', ...
    'subjectIDs', ...
    'chanLabelsRef', ...
    'freqRange', ...
    'alphaRange', ...
    'windowSec', ...
    'overlapPct', ...
    'nfftFactor', ...
    'fs', ...
    '-v7.3');

fprintf('\nSaved QC file:\n%s\n', matFile);
%% ========================================================================
% FIGURE 1: LOG-FREQUENCY POWER SPECTRUM
%% ========================================================================

posteriorChans = {'O1','Oz','O2','POz','Pz'};

[tf, idxPosterior] = ismember(lower(posteriorChans), lower(chanLabelsRef));

idxPosterior = idxPosterior(tf); % keep only valid ones

if isempty(idxPosterior)
    error('Posterior channels not found.');
end

freqMask = f >= freqRange(1) & f <= freqRange(2);
fPlot = f(freqMask);

dataPlot = squeeze(mean(allPowerAllChan(:,idxPosterior,freqMask), 2, 'omitnan'));
if isvector(dataPlot)
    dataPlot = dataPlot(:)';
end

freqResolution = mean(diff(fPlot));
smoothBins = round(smoothWindowHz / freqResolution);

if smoothBins < 1
    smoothBins = 1;
end

if mod(smoothBins,2) == 0
    smoothBins = smoothBins + 1;
end

dataSmooth = smoothdata(dataPlot, 2, 'gaussian', smoothBins);

meanPower = mean(dataSmooth, 1, 'omitnan');
semPower  = std(dataSmooth, 0, 1, 'omitnan') ./ sqrt(size(dataSmooth,1));

upperBound = meanPower + semPower;
lowerBound = meanPower - semPower;

fPlot      = fPlot(:)';
meanPower  = meanPower(:)';
upperBound = upperBound(:)';
lowerBound = lowerBound(:)';

lineColor = [0.78 0.38 0.30];

figure('Color','w','Position',[250 250 950 560]);
hold on;

fill([fPlot fliplr(fPlot)], ...
     [upperBound fliplr(lowerBound)], ...
     lineColor, ...
     'FaceAlpha', 0.25, ...
     'EdgeColor','none');

plot(fPlot, meanPower, ...
    'Color', lineColor, ...
    'LineWidth', 2);

set(gca, ...
    'FontSize', 16, ...
    'FontWeight','bold', ...
    'LineWidth', 2, ...
    'TickDir','out', ...
    'Box','off');

xlabel('Frequency (Hz)', 'FontSize', 18, 'FontWeight','bold');
ylabel('Power (dB)', 'FontSize', 18, 'FontWeight','bold');
title('Posterior (O1/Oz/O2/POz/Pz) resting-state EEG power spectrum', ...
    'FontSize', 16, ...
    'FontWeight','bold');

xlim([1,45]);
xticks([0:5:45])
grid off;

saveas(gcf, fullfile(saveDir, 'RestEEG_LogPowerSpectrum.png'));
saveas(gcf, fullfile(saveDir, 'RestEEG_LogPowerSpectrum.fig'));

print(gcf, ...
    fullfile(saveDir, 'RestEEG_LogPowerSpectrum.pdf'), ...
    '-dpdf', '-painters', '-bestfit');



%% ========================================================================
% FIGURE 2: ALPHA TOPOGRAPHY using EEGLAB TOPOPLOT
%% ========================================================================

meanAlpha = mean(allAlphaPower, 1, 'omitnan');

EEGtmp = pop_loadset('filename', files(1).name, 'filepath', dataDir);
EEGtmp = eeg_checkset(EEGtmp);

chanLabelsEEG = {EEGtmp.chanlocs.labels};

[tf, loc] = ismember(lower(chanLabelsEEG), lower(chanLabelsRef));

alphaForTopo = nan(1, numel(chanLabelsEEG));
alphaForTopo(tf) = meanAlpha(loc(tf));

if any(~tf)
    warning('Some EEG channels were not found in alpha data:');
    disp(chanLabelsEEG(~tf)');
end

figure('Color','w','Position',[250 250 700 600]);

topoplot(alphaForTopo, EEGtmp.chanlocs, ...
    'electrodes','on', ...
    'style','map', ...
    'numcontour', 6, ...
    'whitebk','on');

caxis([-5 2]);

cb = colorbar;
ylabel(cb, 'Alpha power (dB)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

title(sprintf('Resting-state alpha power topography (%d-%d Hz)', ...
    alphaRange(1), alphaRange(2)), ...
    'FontSize', 20, ...
    'FontWeight','bold');

set(gca, 'FontSize', 16, 'FontWeight','bold');

saveas(gcf, fullfile(saveDir, 'RestEEG_AlphaTopography.png'));
saveas(gcf, fullfile(saveDir, 'RestEEG_AlphaTopography.fig'));

print(gcf, ...
    fullfile(saveDir, 'RestEEG_AlphaTopography.pdf'), ...
    '-dpdf', '-painters', '-bestfit');

%% ========================================================================
% FIGURE 3: CHANNEL x PARTICIPANT HEATMAP
%% ========================================================================

broadbandPower = squeeze(mean(allPowerAllChan(:,:,freqMask), 3, 'omitnan'));

figure('Color','w','Position',[250 250 1100 700]);

imagesc(broadbandPower');
axis tight;

xlabel('Participant', 'FontSize', 18, 'FontWeight','bold');
ylabel('Channel', 'FontSize', 18, 'FontWeight','bold');

title('Channel-level resting EEG power QC heatmap', ...
    'FontSize', 20, ...
    'FontWeight','bold');

yticks(1:numel(chanLabelsRef));
yticklabels(chanLabelsRef);

colormap(parula);

cb = colorbar;
ylabel(cb, 'Mean power 1–45 Hz (dB)', ...
    'FontSize', 16, ...
    'FontWeight','bold');

set(gca, ...
    'FontSize', 12, ...
    'FontWeight','bold', ...
    'LineWidth', 1.5, ...
    'TickDir','out', ...
    'Box','off');

saveas(gcf, fullfile(saveDir, 'RestEEG_ChannelParticipantHeatmap.png'));
saveas(gcf, fullfile(saveDir, 'RestEEG_ChannelParticipantHeatmap.fig'));

print(gcf, ...
    fullfile(saveDir, 'RestEEG_ChannelParticipantHeatmap.pdf'), ...
    '-dpdf', '-painters', '-bestfit');

fprintf('\nResting-state EEG QC complete.\nOutputs saved in:\n%s\n', saveDir);