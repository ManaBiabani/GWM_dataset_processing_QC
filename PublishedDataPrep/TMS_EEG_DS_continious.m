%% TMS-EEG pulse artefact removal, interpolation, and downsampling

% Loads single-pulse TMS-EEG Curry files, assigns event labels by
% stimulation site, removes the TMS pulse artefact, interpolates the removed
% data segment, downsamples to 1000 Hz, and saves one EEGLAB .set file per
% participant and stimulation condition.

clearvars; close all; clc;

%% User settings

eeglabPath = '';   % e.g., '/path/to/eeglab2021.0'
pathIn     = '';   % folder containing raw subject folders
pathOut    = '';   % folder for processed TMS-EEG outputs

targetSamplingRateHz = 1000;
channelsToRemove = {'31', '32', 'Trigger'};

pulseWindowMs = [-1, 5];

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

    suffix = {'DLPFC'; 'FEF'; 'PP'; 'SHAM'};

    % Some participants have fewer available stimulation blocks.
    if strcmp(subjectID, '104')
        suffix = {'FEF'; 'PP'};
    elseif strcmp(subjectID, '078') || strcmp(subjectID, '127')
        suffix = {'DLPFC'; 'FEF'; 'PP'};
    end

    for suf = 1:numel(suffix)

        conditionName = suffix{suf};

        switch conditionName
            case 'SHAM'
                trigName = 'Control';
            case 'DLPFC'
                trigName = 'Prefrontal';
            case 'FEF'
                trigName = 'Premotor';
            case 'PP'
                trigName = 'Parietal';
            otherwise
                error('Unknown stimulation condition: %s', conditionName);
        end

        curryFile = fullfile(pathIn, ...
            ['sub-GWM', subjectID], ...
            'TMSEEG', ...
            ['GWM', subjectID, '_SP_', conditionName], ...
            ['GWM', subjectID, '_SP_', conditionName, '.dap']);

        if ~isfile(curryFile)
            warning('Curry file not found for subject %s, condition %s: %s', ...
                subjectID, conditionName, curryFile);
            continue;
        end

        fprintf('  Loading %s\n', curryFile);

        EEG = loadcurry(curryFile, 'CurryLocations', 'False');

        EEG = pop_chanedit(EEG, 'lookup', chanLocFile);

        % Relabel all pulse events according to stimulation condition.
        for ev = 1:numel(EEG.event)
            EEG.event(ev).type = trigName;
        end

        EEG = pop_select(EEG, 'nochannel', channelsToRemove);

        % Store original channel locations for later interpolation steps.
        EEG.allchan = EEG.chanlocs;

        EEG = pop_tesa_removedata(EEG, pulseWindowMs, [], {trigName});

        EEG = pop_tesa_interpdata(EEG, 'cubic', [1 1]);

        EEG = pop_resample(EEG, targetSamplingRateHz);

        outputName = [subjectID, '_', trigName, '_pulseRmv_cubicInt_ds.set'];

        EEG = pop_saveset(EEG, 'filepath', pathOut, 'filename', outputName);

        fprintf('  Saved %s\n', outputName);

    end
