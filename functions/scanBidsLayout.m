function [layout, summary] = scanBidsLayout(srcPath, extFilt, verbose)
% scanBidsLayout  Discover session/modality groups under a BIDS(-like) root.
%
% Group definition:
%   group folder = folder containing files matching extFilt
%   session      = first folder name matching "ses-*", otherwise "unknown"
%   modality     = folder name immediately under session if it matches known BIDS datatypes,
%                 otherwise fall back to leaf folder name
%
% Example:
%   .../sub-XX/ses-preop/anat/*.nii  -> session=preop, modality=anat
%
% Inputs
%   srcPath (char|string): existing folder
%   extFilt:
%       - "all" (default): scan all known extensions in this function
%       - string scalar: one extension, e.g. ".nii" or ".edf"
%       - string array : multiple extensions, e.g. [".nii" ".nii.gz" ".json"]
%
% Outputs
%   layout (struct array) with fields:
%       - session  (char)
%       - modality (char)
%       - folder   (char)
%       - files    (string array of full paths)
%   summary (struct): summary.(session).(modality) = N files

    arguments
        srcPath {mustBeTextScalar}
        extFilt = "all"
        verbose logical =false
    end

    srcPath = string(srcPath);

    if ~isfolder(srcPath)
        error('scanBidsLayout:InvalidPath', 'srcPath does not exist: %s', srcPath);
    end

    % --- Known BIDS datatypes (folder names) ---
    knownModalities = ["anat","func","dwi","perf","fmap","pet","ct","ieeg","eeg","meg","beh"];

    % --- Known extensions (expand as needed) ---
    knownExtensions = [ ...
        ".nii", ".nii.gz", ...
        ".json", ".tsv", ".tsv.gz", ...
        ".bval", ".bvec", ...
        ".edf", ".mefd", ".dat" ...
    ];

    % --- Normalize extFilt into a string array of extensions ---
    extFilt = normalizeExtFilter(extFilt, knownExtensions);

    % --- Build dir patterns (dir wants wildcards like '*.nii') ---
    patterns = "*" + extFilt;  % e.g. "*.nii", "*.nii.gz"

    % --- Find all matching files recursively ---
    allFiles = dir();
    allFiles = allFiles([]);  % empty struct with correct fields
    for p = 1:numel(patterns)
        allFiles = [allFiles; dir(fullfile(srcPath, "**", patterns(p)))]; %#ok<AGROW>
    end

    % Keep files only (dir can return folders in some cases)
    if ~isempty(allFiles)
        allFiles = allFiles(~[allFiles.isdir]);
    end

    if isempty(allFiles)
        layout = struct('session',{},'modality',{},'folder',{},'files',{});
        summary = struct();
        fprintf('No matching files found under: %s\n', srcPath);
        return
    end

    % --- Group by containing folder ---
    allFolders = string({allFiles.folder}).';
    groupFolders = unique(allFolders);

    layout = struct('session',{},'modality',{},'folder',{},'files',{});
    gIdx = 0;

    for k = 1:numel(groupFolders)
        gFolder = groupFolders(k);

        idxHere = find(allFolders == gFolder);
        fileList = strings(numel(idxHere),1);
        for j = 1:numel(idxHere)
            fileList(j) = string(fullfile(allFiles(idxHere(j)).folder, allFiles(idxHere(j)).name));
        end

        % --- Parse session token ---
        parts = split(gFolder, filesep);
        sesToken = "unknown";
        sesPos = 0;
        for p = 1:numel(parts)
            if startsWith(parts(p), "ses-")
                sesToken = extractAfter(parts(p), "ses-");
                sesPos = p;
                break
            end
        end

        % --- Parse modality token ---
        modalityToken = "";
        if sesPos > 0 && sesPos < numel(parts)
            cand = lower(parts(sesPos+1));
            if any(cand == knownModalities)
                modalityToken = cand;
            end
        end
        if strlength(modalityToken) == 0
            modalityToken = lower(parts(end));
        end

        gIdx = gIdx + 1;
        layout(gIdx).session  = char(sesToken);
        layout(gIdx).modality = char(modalityToken);
        layout(gIdx).folder   = char(gFolder);
        layout(gIdx).files    = fileList;
    end

    % --- Build summary ---
    summary = struct();
    for k = 1:numel(layout)
        ses = string(layout(k).session);
        mod = string(layout(k).modality);

        if ~isfield(summary, ses)
            summary.(ses) = struct();
        end
        if ~isfield(summary.(ses), mod)
            summary.(ses).(mod) = 0;
        end
        summary.(ses).(mod) = summary.(ses).(mod) + numel(layout(k).files);
    end

    if verbose
        if exist('printstruct','file') == 2
            printstruct(summary);
        else
            disp('Discovered session/modality groups (file counts):');
            disp(summary);
        end
    end
end

% ---------- helpers ----------

function extFiltOut = normalizeExtFilter(extFiltIn, knownExtensions)
    % Accept:
    %   "all"
    %   ".nii" or [".nii" ".nii.gz"]
    %   "nii"  (we will add leading dot)

    if ischar(extFiltIn)
        extFiltIn = string(extFiltIn);
    end

    if isstring(extFiltIn)
        if isscalar(extFiltIn) && lower(extFiltIn) == "all"
            extFiltOut = knownExtensions;
            return
        end

        extFiltOut = extFiltIn(:).';
    else
        error('scanBidsLayout:InvalidExtFilter', 'extFilt must be char or string.');
    end

    % Normalize: ensure leading dot for typical extensions, except things like ".nii.gz"
    for i = 1:numel(extFiltOut)
        e = extFiltOut(i);

        % allow ".nii.gz" as-is
        if startsWith(e, ".")
            continue
        end

        % allow "nii.gz" -> ".nii.gz"
        extFiltOut(i) = "." + e;
    end
end

function mustBeTextScalar(x)
    if ~(ischar(x) || (isstring(x) && isscalar(x)))
        error('Input must be char or a scalar string.');
    end
end