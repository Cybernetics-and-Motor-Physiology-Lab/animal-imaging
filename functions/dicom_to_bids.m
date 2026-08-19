function [BIDSmap, dcmInfo] = dicom_to_bids(inputData, subjectID, jsonRulesPath)
% Wrapper for GUI for BIDS structure creation
% Inspired by code from leadDBS Andreas Horn, Andrea Kühn. Lead-DBS: A toolbox for deep brain stimulation electrode localizations and visualizations. NeuroImage, 2014.
% Copyright (C) 2021 Charite University Medicine Berlin, Movement Disorders Unit
% Johannes Achtzehn

    % ---------- Input Validation ----------
    if nargin < 1 || isempty(inputData)
        inputData = uigetdir(pwd,'Select root directory containing DICOM folder');
        if inputData == 0
            error('No directory selected.');
        end
    end
    if nargin < 2 || isempty(subjectID)
        subjectID = "XX";   % Default subject
    else
        subjectID = string(subjectID);
    end
    % ---------- Handle JSON rules ----------
    if nargin < 3 || isempty(jsonRulesPath)
        % Default rule file located next to this function
        jsonRulesPath = fullfile(fileparts(mfilename('fullpath')), ...
            'name_extraction_rules.json');
    else
        jsonRulesPath = string(jsonRulesPath);
        if ~isfile(jsonRulesPath)
            error('Specified jsonRulesPath does not exist.');
        end
    end

    % ---------- Determine Input Type ----------
    if isstruct(inputData)
        % Precomputed struct
        dcmInfo = inputData;
    elseif ischar(inputData) || isstring(inputData)
        dcmInfo = scanDICOMfolders(inputData);
    else
        error('inputData must be either a struct or a valid folder path.');
    end

    % ------ Extract additional labels from DICOM ------
    for i=1:numel(dcmInfo)
        desc = dcmInfo(i).seriesDescription;
        modality = dcmInfo(i).modality;
        labelStruct = parseSeriesToBidsLabels(desc, modality, jsonRulesPath);
        dcmInfo(i).acq = labelStruct.acqLabel;
        dcmInfo(i).include = labelStruct.include;
        dcmInfo(i).contrast = labelStruct.ce;
    end

    % ---------- Convert to Table for GUI ----------
    inputTable = struct2table(dcmInfo);
    inputTable = sortrows(inputTable,"session");

    % ---------- Launch GUI ----------
    app = dicom_to_bids_GUI(inputTable, subjectID);
    try
        uiwait(app.UIFigure);
        if isvalid(app)
            BIDSmap = app.OutputStructure;
            delete(app);
        else
            BIDSmap = [];
        end

    catch ME
        if exist('app','var') && isvalid(app)
            delete(app);
        end
        rethrow(ME);
    end
end
