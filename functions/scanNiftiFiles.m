function niftiInfo = scanNiftiFiles(rootPath)
    % ---------- Validate rootPath ----------
    rootPath = string(rootPath);
    if ~isfolder(rootPath)
        error('Provided rootPath does not exist.');
    end

    % ---------- Find all Nifti files ----------
    allFiles = dir(fullfile(rootPath,'**'));
    names = {allFiles.name};
    mask = ~cellfun(@isempty, regexp(names, '\.nii(\.gz)?$', 'once'));
    niftiFiles = allFiles(mask);
    % Remove duplicates (same name, just zippe/unzipped); Get file names wthout the extension

    if isempty(niftiFiles)
        error('No NIfTI files found in %s', str);
    end

    mapStruc= struct();
    % ---------- Go through the  NIfTI file ----------
    for i = 1:numel(allFiles)
        folderPath = string(niftiFiles(i).folder);
        sessionName = extractSessionFromPath(folderPath);


    end

    % Remove any empty entries caused by failed dicominfo
    emptyMask = arrayfun(@(s) isempty(fieldnames(s)), niftiInfo);
    niftiInfo(emptyMask) = [];
end

%% Helper function
function sessionName = extractSessionFromPath(folderPath)

    parts = strsplit(folderPath, filesep);

    idx = find(strcmpi(parts,'raw'),1);

    if isempty(idx) || idx+1 > numel(parts)
        sessionName = "unknown";
    else
        sessionName = string(parts{idx+1});
    end

end