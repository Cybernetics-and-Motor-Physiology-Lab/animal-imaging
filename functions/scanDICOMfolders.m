function dcmInfo = scanDICOMfolders(rootPath)
    % ---------- Validate rootPath ----------
    rootPath = string(rootPath);
    if ~isfolder(rootPath)
        error('Provided rootPath does not exist.');
    end

    % ---------- Find all DICOM files ----------
    dcmFiles = dir(fullfile(rootPath,'**','*.dcm'));
    dcmFiles = dcmFiles(~[dcmFiles.isdir]);

    if isempty(dcmFiles)
        error('No DICOM files found under provided rootPath.');
    end

    % Get unique parent folders only
    parentFolders = unique(string({dcmFiles.folder}));

    n = numel(parentFolders);
    dcmInfo = repmat(struct(), n, 1);

    % ---------- Process each DICOM series folder ----------
    for i = 1:n
        folderPath = parentFolders(i);
        filesInFolder = dir(fullfile(folderPath,'*.dcm'));
        try
            info = dicominfo(fullfile(folderPath, filesInFolder(1).name));
        catch
            warning('Could not read DICOM header in %s', folderPath);
            continue
        end

        sessionName = extractSessionFromPath(folderPath);

        desc = string(info.SeriesDescription);
        modality = string(info.Modality);

        suffix = autoClassifySuffix(desc, modality);
        % labelStruct = parseSeriesToBidsLabels(desc, modality, jsonRulesPath);

        % dcmInfo(i).include = labelStruct.include;
        dcmInfo(i).dicomPath = folderPath;
        dcmInfo(i).seriesDescription = desc;
        dcmInfo(i).session = sessionName;
        dcmInfo(i).modality = modality;
        dcmInfo(i).suffix = suffix;
        % dcmInfo(i).contrast = labelStruct.ce;
        % dcmInfo(i).acq = labelStruct.acqLabel;
    end

    % Remove any empty entries caused by failed dicominfo
    emptyMask = arrayfun(@(s) isempty(fieldnames(s)), dcmInfo);
    dcmInfo(emptyMask) = [];
end

%% Helper function
function sessionName = extractSessionFromPath(folderPath)

    parts = strsplit(folderPath, filesep);

    idx = find(strcmpi(parts,'DICOM'),1);

    if isempty(idx) || idx+1 > numel(parts)
        sessionName = "unknown";
    else
        sessionName = string(parts{idx+1});
    end

end