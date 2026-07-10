## Repository contents

This repository contains MATLAB scripts used for preparing and quality-checking the EEG, TMS-EEG, and behavioural data associated with the published dataset.

- `CleaningForQC/`: Scripts used to generate cleaned EEG files for quality-control analyses. These scripts apply preprocessing steps required for QC inspection and summary plotting.

- `PublishedDataPrep/`: Scripts used to prepare EEG files for public dataset release, including minimal preprocessing, downsampling, TMS-pulse removal, and interpolation steps where applicable.

- `QC_plots/`: Scripts used to generate behavioural, EEG, TMS-EEG, and task-related QC summaries and figures.

## Notes

Task-administration scripts are not redistributed in this repository because some include third-party or institutionally authored code for which redistribution permissions have not been confirmed. Details of the task implementation are provided in the manuscript and BIDS metadata.


## Requirements

The scripts were developed using MATLAB. Some scripts require additional toolboxes or software, including:

- EEGLAB
- FieldTrip
- RELAX Toolbox
- Statistics and Machine Learning Toolbox
- Signal Processing Toolbox
