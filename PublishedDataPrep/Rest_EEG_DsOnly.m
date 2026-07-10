%% Resting EEG downsampling

% Loads resting-state EEG Curry files, removes non-EEG channels,
% downsamples to 1000 Hz, and saves one EEGLAB .set file per participant.

clearvars; close all; clc;

%% User settings

eeglabPath = '';   % e.g., '/path/to/eeglab2021.0'
pathIn     = '';   % folder containing raw subject folders
pathOut    = '';   % folder for downsampled resting EEG outputs

targetSamplingRateHz = 1000;
channelsToRemove = {'31', '32', 'Trigger'};

% Participants excluded from this preprocessing step.
excludedIDs = {'030', '062'};

%% Check paths

if isempty(eeglabPath) || ~isfolder(eeglabPath)
    error('Set eeglabPath to your local EEGLAB installation folder.');
end

if isempty(pathIn) || ~isfolder(pathIn)
    error('Set pathIn to the folder containing the raw data.');
end

if isempty(pathOut)
    error('Set pathOut to the desired output folder.');
end

if ~isfolder(pathOut)
    mkdir(pathOut);
end

%% Initialise EEGLAB

addpath(genpath(eeglabPath));
eeglab;

%% Load participant IDs

participants = readtable('participants.tsv', 'FileType', 'text');

ID = participants.participant_id;
ID = erase(ID, 'sub-');

%% Process participants

for idx = 1:numel(ID)

    subjectID = ID{idx};

    if ismember(subjectID, excludedIDs)
        fprintf('Skipping subject %s\n', subjectID);
        continue;
    end

    fprintf('\nProcessing subject %s (%d/%d)\n', subjectID, idx, numel(ID));

    curryFile = fullfile(pathIn, ...
        ['sub-GWM', subjectID], ...
        'TMSEEG', ...
        ['GWM', subjectID, '_REST'], ...
        ['GWM', subjectID, '_REST.dap']);

    if ~isfile(curryFile)
        warning('Curry file not found for subject %s: %s', subjectID, curryFile);
        continue;
    end

    EEG = loadcurry(curryFile, 'CurryLocations', 'False');

    EEG = pop_select(EEG, 'nochannel', channelsToRemove);

    EEG = pop_resample(EEG, targetSamplingRateHz);

    outputName = [subjectID, '_rest_ds.set'];

    EEG = pop_saveset(EEG, 'filename', outputName, 'filepath', pathOut);

    fprintf('  Saved %s\n', outputName);

end