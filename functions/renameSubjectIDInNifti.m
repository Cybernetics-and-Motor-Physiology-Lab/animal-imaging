function renameSubjectIDInNifti(niftiDir, oldID, newID)
% renameSubjectIDInNifti Recursively rename files and folders under niftiDir.
%
% Example:
%   renameSubjectIDInNifti('/path/to/nifti', 'sub-c03', 'sub-c02')

    %% Validate inputs
    if nargin < 3
        error('Usage: renameSubjectIDInNifti(niftiDir, oldID, newID)');
    end

    warning('This process will rename all the files!!')
    niftiDir = string(niftiDir);
    oldID = string(oldID);
    newID = string(newID);

    if ~isfolder(niftiDir)
        error('niftiDir does not exist: %s', niftiDir);
    end

    if oldID == newID
        warning('oldID and newID are identical. Nothing to do.');
        return
    end

    %% Find all files and folders recursively
    items = dir(fullfile(niftiDir, '**', '*'));
    items = items(~ismember({items.name}, {'.', '..'}));

    % Build full paths
    fullPaths = strings(numel(items), 1);
    for i = 1:numel(items)
        fullPaths(i) = fullfile(items(i).folder, items(i).name);
    end

    % Keep only paths containing oldID
    containsOld = contains(fullPaths, oldID);
    fullPaths = fullPaths(containsOld);

    if isempty(fullPaths)
        fprintf('No files or folders containing "%s" were found under %s\n', oldID, niftiDir);
        return
    end

    %% Sort by path depth descending, so deepest items rename first
    depths = count(fullPaths, filesep);
    [~, order] = sort(depths, 'descend');
    fullPaths = fullPaths(order);

    %% Rename
    nRenamed = 0;

    for i = 1:numel(fullPaths)
        src = fullPaths(i);

        if ~isfile(src) && ~isfolder(src)
            continue
        end

        dst = replace(src, oldID, newID);

        if src == dst
            continue
        end

        if isfile(dst) || isfolder(dst)
            warning('Target already exists, skipping:\n  %s\n  -> %s', src, dst);
            continue
        end

        [dstParent, ~, ~] = fileparts(dst);
        if ~isfolder(dstParent)
            warning('Parent folder missing for target, skipping:\n  %s', dst);
            continue
        end

        [ok, msg] = movefile(src, dst);
        if ok
            fprintf('Renamed:\n  %s\n  -> %s\n', src, dst);
            nRenamed = nRenamed + 1;
        else
            warning('Failed to rename:\n  %s\nReason: %s', src, msg);
        end
    end

    fprintf('Done. Renamed %d item(s).\n', nRenamed);
end