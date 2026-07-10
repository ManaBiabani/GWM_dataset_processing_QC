%% Task EEG downsampling and merging

% Loads task EEG .set files, applies standard channel locations, removes
% non-EEG channels, downsamples to 1000 Hz, merges blocks within each
% participant, and saves one EEGLAB .set file per participant.

clearvars; close all; clc;

%% User settings

eeglabPath = '';   % e.g., '/path/to/eeglab2021.0'
pathIn     = '';   % folder containing *_WM*_triggersCorrected.set files
pathOut    = '';   % folder for downsampled and merged outputs

targetSamplingRateHz = 1000;
channelsToRemove = {'31', '32', 'Trigger'};

%% Check paths

if isempty(eeglabPath) || ~isfolder(eeglabPath)
    error('Set eeglabPath to your local EEGLAB installation folder.');
end

if isempty(pathIn) || ~isfolder(pathIn)
    error('Set pathIn to the folder containing the input .set files.');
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

chanLocFile = fullfile(eeglabPath, ...
    'plugins', 'dipfit', 'standard_BESA', 'standard-10-5-cap385.elp');

if ~isfile(chanLocFile)
    error('Channel-location file not found: %s', chanLocFile);
end

%% Load participant IDs

participants = readtable('participants.tsv', 'FileType', 'text');

ID = participants.participant_id;
ID = erase(ID, 'sub-');

%% Process participants

for idx = 1:numel(ID)

    subjectID = ID{idx};
    fprintf('\nProcessing subject %s (%d/%d)\n', subjectID, idx, numel(ID));

    EEG = [];
    ALLEEG = [];

    filePattern = fullfile(pathIn, [subjectID, '_WM*_triggersCorrected.set']);
    allFiles = dir(filePattern);
    fileList = {allFiles.name};

    if isempty(fileList)
        warning('No files found for subject %s. Skipping.', subjectID);
        continue;
    end

    for suf = 1:numel(fileList)

        fprintf('  Loading %s\n', fileList{suf});

        EEG = pop_loadset('filepath', pathIn, 'filename', fileList{suf});

        EEG = pop_chanedit(EEG, 'lookup', chanLocFile);

        EEG = pop_select(EEG, 'nochannel', channelsToRemove);

        EEG = pop_resample(EEG, targetSamplingRateHz);

        [ALLEEG, EEG] = eeg_store(ALLEEG, EEG, suf);

    end

    EEG = pop_mergeset(ALLEEG, 1:numel(fileList), 0);

    outputName = [subjectID, '_mergedBlocks_task_ds.set'];

    EEG = pop_saveset(EEG, 'filename', outputName, 'filepath', pathOut);

    fprintf('  Saved %s\n', outputName);

end