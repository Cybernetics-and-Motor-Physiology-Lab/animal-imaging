% imagingPipeline
% MATLAB workflow for organizing and processing animal MRI/CT data, including
% DICOM-to-BIDS conversion, SPM coregistration/segmentation, ANTs normalization,
% surface extraction, and ECoG/DBS localization utilities.
%
% External dependencies are listed in the accompanying example scripts/README.
%
classdef imagingPipeline
    properties
       dataRoot         string   % Root folder path containing all the imaging data
       subjectID        string
       DICOM_dir        string
       DICOM_series     struct
       DICOM_toProcess  string
       naming_extraction_rules string
       DICOM_to_BIDS_conversion_map      struct
       BIDS             struct
       CT_dimSwap = {'x', 'z', '-y'}; %{'-x', 'z', 'y'};  % flips YZ coordinates and mirrors X coordinates
       MRI_dimSwap = {'x', 'z', '-y'}; %flips YZ and reverse Y coordinates
       knownModalities = ["anat","func","dwi","perf","ct","pet"];
       referenceImages  struct
       atlases struct
       activeAtlas string
       brainMask string
       ANTsPath string
       DBSreslice_dir string
       surface_dir string
       lastSurface string
       brainStruct  string
    end

    properties (Dependent)
       nifti_dir            string
       nifti_raw            string
       nifti_derivatives    string
    end

    methods
        %% ------------- Constructor -----------
        function obj = imagingPipeline(dataRoot)  % Constructor
            if nargin == 0 || isempty(dataRoot)
                selectedDir = uigetdir(pwd, ...
                    'Select Root directory for imaging studies');
                if selectedDir == 0
                    error('No directory selected. imagingPipeline not initialized.');
                end
                obj.dataRoot = selectedDir;
            else
                obj.dataRoot = dataRoot;
            end

            % Create nifti Folder if it doesn't yet exist
            if ~exist(obj.nifti_dir, 'dir')
                mkdir(obj.nifti_dir);
            end
        end

        %% ------------- Get / Set Functions --------
        function val = get.nifti_dir(obj)
            val = fullfile(obj.dataRoot, 'nifti');
        end

        function val = get.nifti_raw(obj)
            val = fullfile(obj.nifti_dir, 'raw');
        end

        function val = get.nifti_derivatives(obj)
            val = fullfile(obj.nifti_dir, 'derivatives');
        end

        %% ------------ Helper Functions ------------
        function savePipe(obj)
            root = obj.dataRoot;
            fname = obj.subjectID +'_pipe.mat';
            % ----- Save pipe in the root folder -----
            fpath = fullfile(root, fname);
            if confirmOverwrite(fpath)
                save(fpath, 'obj', '-v7.3');
                disp('Saved pipeline into ' + fpath);
            end
        end

        function p = resolvePath(obj, p)
            % resolvePath  Convert relative path to absolute using obj.dataRoot
            % and normalize it using Java canonical paths.
            if isempty(p)
                error('Path cannot be empty.');
            end
            p = char(string(p));
            % Determine if path is absolute
            if isAbsolutePath(p)
                fullPath = p;
            else
                fullPath = fullfile(obj.dataRoot, p);
            end
            % Normalize and resolve .., ., symbolic links
            try
                jFile = java.io.File(fullPath);
                fullPath = char(jFile.getCanonicalPath());
            catch
                % Fallback if Java fails
                fullPath = char(fullfile(fullPath));
            end
            p = string(fullPath);
        end

        function obj = markConverted(obj, seriesPath)
            seriesPath = string(seriesPath);
            % --- Update persistent tracking table ---
            allPaths = string({obj.DICOM_series.dicomPath}).';
            idx = (allPaths == seriesPath);

            if any(idx)
                % Mark all matches (should normally be exactly one)
                for ii = find(idx).'
                    obj.DICOM_series(ii).Converted = true;
                    obj.DICOM_series(ii).LastError = "";
                    obj.DICOM_series(ii).LastSeen  = datetime('now'); % optional but useful
                end
            else
                warning('markConverted: seriesPath not found in DICOM_series: %s', seriesPath);
            end

            % --- Remove from temporary processing list (string array) ---
            if isprop(obj,'DICOM_toProcess') && ~isempty(obj.DICOM_toProcess)
                obj.DICOM_toProcess(obj.DICOM_toProcess == seriesPath) = [];
            end
        end

        function obj = markFailed(obj, seriesPath, msg)
            seriesPath = string(seriesPath);
            msg = string(msg);
            allPaths = string({obj.DICOM_series.dicomPath}).';
            idx = (allPaths == seriesPath);
            if any(idx)
                for ii = find(idx).'
                    obj.DICOM_series(ii).Converted = false;
                    obj.DICOM_series(ii).LastError = msg;
                    obj.DICOM_series(ii).LastSeen  = datetime('now'); % optional
                end
            else
                warning('markFailed: seriesPath not found in DICOM_series: %s', seriesPath);
            end
        end

        function obj = markExcluded(obj, seriesPath)
            seriesPath = string(seriesPath);
            allPaths = string({obj.DICOM_series.dicomPath}).';
            idx = (allPaths == seriesPath);
            if any(idx)
                for ii = find(idx).'
                    obj.DICOM_series(ii).Excluded = true;
                    obj.DICOM_series(ii).LastSeen = datetime('now'); % optional
                end
            else
                warning('markExcluded: seriesPath not found in DICOM_series: %s', seriesPath);
            end

            % Remove from processing list if present
            if isprop(obj,'DICOM_toProcess') && ~isempty(obj.DICOM_toProcess)
                obj.DICOM_toProcess(obj.DICOM_toProcess == seriesPath) = [];
            end
        end

        function fname = buildBIDSFilename(obj, idx)
            subj = obj.subjectID;
            ses  = obj.DICOM_to_BIDS_conversion_map(idx).Session;
            acq  = obj.DICOM_to_BIDS_conversion_map(idx).Acquisition;
            ce   = obj.DICOM_to_BIDS_conversion_map(idx).Contrast;
            run  = obj.DICOM_to_BIDS_conversion_map(idx).Run;
            suffix = obj.DICOM_to_BIDS_conversion_map(idx).Suffix;

            fname = "sub-" + subj;
            if strlength(ses) > 0
                fname = fname + "_ses-" + ses;
            end
            if strlength(acq) > 0 && acq ~= "-"
                fname = fname + "_acq-" + acq;
            end
            if strlength(ce) > 0 && ce ~= "-"
                fname = fname + "_ce-" + ce;
            end
            if strlength(run) > 0 && run ~= "-"
                fname = fname + "_run-" + run;
            end
            fname = fname + "_" + suffix;
        end

        function obj = initializeBIDS(obj)
            % ---- Validate bids-matlab availability ----
            bidsPath = which('bids.layout');
            if isempty(bidsPath)
                error(['bids-matlab not found on MATLAB path.\n' ...
                    'Add it using: addpath(genpath(''/path/to/bids-matlab''))']);
            end
            fprintf('bids-matlab found at:\n%s\n', bidsPath);
            obj.BIDS = bids.layout(char(obj.nifti_raw), ...
                'index_derivatives', true,...
                'use_schema',false);
        end

        function outputFullPath = copyFolderStructure(obj, templateStructPath, outputStructPath)
            % ---- Validate input arguments ----
            if nargin < 3 || isempty(templateStructPath) || isempty(outputStructPath)
                error('Both templateStructPath and outputStructPath must be specified.');
            end

            templateStructPath = string(templateStructPath);
            outputStructPath   = string(outputStructPath);

            % ---- Resolve full paths ----
            templateFullPath = obj.resolvePath(templateStructPath);

            if ~isfolder(templateFullPath)
                error('Template folder does not exist: %s', templateFullPath);
            end

            outputFullPath = obj.resolvePath(outputStructPath);

            % ---- Check if output folder already exists ----
            if isfolder(outputFullPath)
                choice = questdlg(sprintf(['Folder already exists:\n%s\n\n' ...
                    'Do you want to overwrite it?'], outputFullPath), ...
                    'Confirm Overwrite', 'Yes', 'No', 'No');
                if ~strcmp(choice,'Yes')
                    disp('Copy folder structure cancelled by user.');
                    return;
                end
                rmdir(outputFullPath,'s');
            end

            % ---- Create root output folder ----
            mkdir(outputFullPath);

            % ---- Get folder structure from template ----
            folderList = dir(templateFullPath);
            folderList = folderList([folderList.isdir]);

            % Recursively get all subfolders
            subFolders = dir(fullfile(templateFullPath,'**','*'));
            subFolders = subFolders([subFolders.isdir]);

            % Remove '.' '..' and hidden/system folders
            names = {subFolders.name};
            validMask = ~ismember(names,{'.','..','.DS_Store'});
            subFolders = subFolders(validMask);

            % ---- Create folder hierarchy in output ----
            for i = 1:numel(subFolders)
                % Compute relative path
                relPath = strrep(subFolders(i).folder, templateFullPath, '');
                relPath = strrep(relPath, templateFullPath + filesep, '');
                % Full new path
                newPath = fullfile(outputFullPath, relPath, subFolders(i).name);
                if ~isfolder(newPath)
                    mkdir(newPath);
                end
            end

            fprintf('Folder structure copied from:\n%s\nTo:\n%s\n', ...
                templateFullPath, outputFullPath);
        end

        function [groups, summary] = discoverNIfTIGroups(obj, srcPath)
            % discoverNIfTIGroups  Discover session/modality groups under a NIfTI root.
            % Group definition:
            %   group folder = folder containing nifti files
            %   session = first folder name matching "ses-*", otherwise "unknown"
            %   modality = immediate folder name under session if it matches known BIDS datatypes
            %
            % Example:
            %   .../sub-XX/ses-preop/anat/*.nii  -> session=preop, modality=anat
            %
            % Inputs
            %   srcPath (char|string): absolute path or relative to obj.nifti_dir
            %
            % Outputs
            %   groups  (struct array) with fields:
            %           - session  (char)
            %           - modality (char)
            %           - folder   (char)
            %           - files    (string array full paths)
            %   summary (struct): summary.(session).(modality) = N files

            arguments
                obj
                srcPath {mustBeTextScalar}
            end

            % ---- Resolve srcPath relative to obj.nifti_dir if needed ----
            srcPath = string(srcPath);
            if isfolder(srcPath)
                fullPath = srcPath;
            else
                if ~isprop(obj,'nifti_dir') || strlength(string(obj.nifti_dir)) == 0
                    error('discoverNIfTIGroups:MissingNIfTIDir', ...
                        'srcPath is relative but obj.nifti_dir is not set.');
                end
                fullPath = fullfile(string(obj.nifti_dir), srcPath);
            end
            fullPath = string(fullfile(fullPath)); % normalize

            if ~isfolder(fullPath)
                error('discoverNIfTIGroups:InvalidPath', ...
                    'srcPath does not exist: %s', fullPath);
            end

            [groups, summary] = scanBidsLayout(fullPath, [".nii", ".nii.gz"], true);
        end

        function obj = addAtlas(obj)
            % addAtlas  Create a new atlas entry in obj.atlases
            % ---- Initialize atlas container if needed ----
            if ~isprop(obj,'atlases') || isempty(obj.atlases)
                obj.atlases = struct();
            end

            % ---- Ask user for atlas name ----
            answer = inputdlg('Enter atlas name:', ...
                'Add Atlas', [1 50]);
            if isempty(answer)
                disp('Atlas creation cancelled.');
                return
            end
            atlasName = string(answer{1});
            atlasName = matlab.lang.makeValidName(atlasName);
            if strlength(atlasName) == 0
                error('Invalid atlas name.');
            end

            % ---- Check if atlas already exists ----
            if isfield(obj.atlases, atlasName)
                choice = questdlg(sprintf( ...
                    'Atlas "%s" already exists. Overwrite?', atlasName), ...
                    'Confirm Overwrite','Yes','No','No');
                if ~strcmp(choice,'Yes')
                    disp('Atlas creation cancelled.');
                    return
                end
            end

            % ---- Select atlas directory ----
            disp('Select atlas directory')
            atlasDir = uigetdir(obj.dataRoot, ...
                'Select atlas directory');
            if atlasDir == 0
                disp('Atlas directory selection cancelled.');
                return
            end
            atlasDir = string(atlasDir);

            % ---- Create atlas structure ----
            obj.atlases.(atlasName).path     = atlasDir;
            obj.atlases.(atlasName).template = "";
            obj.atlases.(atlasName).TPM      = "";
            obj.atlases.(atlasName).labels   = "";
            obj.atlases.(atlasName).masks    = struct();

            % ---- Inform user ----
            fprintf('Atlas "%s" added.\n', atlasName);
            fprintf('Path: %s\n', atlasDir);

        end

        function obj = selectAtlas(obj)
            % selectAtlas  Select active atlas from obj.atlases
            % ---- Check atlas list ----
            if ~isprop(obj,'atlases') || isempty(obj.atlases)
                error('No atlases defined. Use addAtlas() first.');
            end

            atlasNames = string(fieldnames(obj.atlases));

            % ---- User selection dialog ----
            disp('Select atlas in the UI')
            [idx, ok] = listdlg( ...
                'PromptString','Select atlas:', ...
                'SelectionMode','single', ...
                'ListString',cellstr(atlasNames), ...
                'Name','Atlas Selection');

            if ~ok
                disp('Atlas selection cancelled.');
                return
            end

            obj.activeAtlas = atlasNames(idx);
            fprintf('Active atlas set to: %s\n', obj.activeAtlas);
        end

        function obj = specifyANTsDirectory(obj, antsDir)
            % specifyANTsDirectory  Detect or set ANTs binary directory
            %
            % Stores the directory containing ANTs binaries (antsRegistration,
            % antsApplyTransforms, etc.) in obj.ANTsPath.

            % ---- Check if directory provided ----
            if nargin >= 2 && ~isempty(antsDir)
                antsDir = string(antsDir);
                if ~isfolder(antsDir)
                    error('Provided ANTs directory does not exist: %s', antsDir);
                end
                obj.ANTsPath = antsDir;
            else

                % ---- Attempt automatic detection ----
                if ispc
                    detectCmd = 'where antsRegistration';
                else
                    detectCmd = 'which antsRegistration';
                end
                [status, cmdout] = system(detectCmd);
                if status == 0 && ~isempty(strtrim(cmdout))
                    % "where" may return multiple matches; use the first one.
                    detected = splitlines(string(strtrim(cmdout)));
                    exePath = detected(1);
                    obj.ANTsPath = string(fileparts(exePath));
                    fprintf('ANTs detected automatically at:\n%s\n', obj.ANTsPath);
                else
                    fprintf('ANTs was not found in the system PATH.\n');
                    fprintf(['Please select the folder containing the ANTs binaries.\n' ...
                        'On macOS/Linux, the installation can often be located with "which antsRegistration".\n']);
                    antsDir = uigetdir(pwd, ...
                        'Select ANTs installation directory (bin folder)');
                    if isequal(antsDir,0)
                        error('ANTs directory selection cancelled.');
                    end
                    obj.ANTsPath = string(antsDir);
                end
            end

            % ---- Verify required binaries ----
            requiredBinaries = ["antsRegistration","antsApplyTransforms"];
            for i = 1:numel(requiredBinaries)
                binaryName = requiredBinaries(i);
                if ispc
                    binaryName = binaryName + ".exe";
                end
                exe = fullfile(obj.ANTsPath, binaryName);
                if ~isfile(exe)
                    error('ANTs binary not found: %s', exe);
                end
            end
            % ---- Add directory to MATLAB PATH environment ----
            currentPath = getenv('PATH');
            pathEntries = string(strsplit(currentPath, pathsep));
            if ~any(pathEntries == obj.ANTsPath)
                setenv('PATH', [char(obj.ANTsPath) pathsep currentPath]);
            end
            % ---- Inform user ----
            fprintf('ANTs directory set to:\n%s\n', obj.ANTsPath);
        end

        
        %% ----------- Image Processing Pipeline Methods ------------
        function obj = specifyDICOM_dir(obj, DICOM_dirpath)
            % Convert DICOM stuides into nifti organized in BIDS structure
            if nargin < 2 || isempty(DICOM_dirpath)          
                defaultPath = fullfile(obj.dataRoot,'DICOM');
                if isfolder(defaultPath)        % If DICOM is inthe rootDir suggest it as a first choice
                    startPath = defaultPath;
                else
                    startPath = obj.dataRoot;
                end
                selected = uigetdir(startPath, ...
                    'Select folder containing the DICOM files');
                if selected == 0
                    error('No DICOM directory selected.');
                end
                obj.DICOM_dir = string(selected);
            else
                DICOM_dirpath = string(DICOM_dirpath);
                if ~isfolder(DICOM_dirpath)
                    error('Provided DICOM_dirpath is not a valid folder.');
                end
                obj.DICOM_dir = DICOM_dirpath;
            end
            disp('DICOM folder set to ' + obj.DICOM_dir)
        end

        function obj = trackDICOMs(obj)
            % ---------- Validate DICOM_dir ----------
            if ~isfolder(obj.DICOM_dir)
                error('Provided DICOM folder does not exist.');
            end
            disp(['Searching for .dcm files in ', obj.DICOM_dir])
            % ---------- Scan DICOM folders ----------
            dicomSeries = scanDICOMfolders(obj.DICOM_dir);
            if isempty(dicomSeries)
                error('No DICOM files found under provided DICOM_dir.');
            end
            % Extract paths as string array
            allPaths = string({dicomSeries.dicomPath}).';

            % ---------- Initialize tracking struct if empty ----------
            if isempty(obj.DICOM_series)
                obj.DICOM_series = dicomSeries;
                nowTime = datetime('now');
                [obj.DICOM_series.Converted] = deal(false);
                [obj.DICOM_series.Excluded]  = deal(false);
                [obj.DICOM_series.LastError] = deal("");
                [obj.DICOM_series.LastSeen]  = deal(nowTime);
                newPaths = allPaths;
            else
                existingPaths = string({obj.DICOM_series.dicomPath}).';
                % ---------- Detect new series ----------
                newPaths = setdiff(allPaths, existingPaths);
                if ~isempty(newPaths)
                    nowTime = datetime('now');
                    isNew = ismember(allPaths, newPaths);
                    newStruct = dicomSeries(isNew);
                    nowTime = datetime('now');
                    [newStruct.Converted] = deal(false);
                    [newStruct.Excluded]  = deal(false);
                    [newStruct.LastError] = deal("");
                    [newStruct.LastSeen]  = deal(nowTime);
                    obj.DICOM_series = [obj.DICOM_series newStruct]; %#ok<AGROW>
                end
                % ---------- Remove series no longer present ----------
                existingPaths = string({obj.DICOM_series.dicomPath}).';
                stillExists = ismember(existingPaths, allPaths);
                obj.DICOM_series = obj.DICOM_series(stillExists);
                % ---------- Update LastSeen for existing ----------
                nowTime = datetime('now');
                for i = 1:numel(obj.DICOM_series)
                    obj.DICOM_series(i).LastSeen = nowTime;
                end
            end

            % ---------- Determine series to process ----------
            toProcessMask = ~[obj.DICOM_series.Converted] & ...
                ~[obj.DICOM_series.Excluded];

            obj.DICOM_toProcess = string({obj.DICOM_series(toProcessMask).dicomPath}).';

            % ---------- Display summary ----------
            fprintf('Total series tracked: %d\n', numel(obj.DICOM_series));
            fprintf('New series detected:  %d\n', numel(newPaths));
            fprintf('Series to process:    %d\n', numel(obj.DICOM_toProcess));
        end

        function obj = organizeDicomToBids(obj, namingRules)
            % Reorganize DICOM files into the BIDS structure
            % Sbject
            %   <session>
            %       <modality>
            %           <SeriesDescription>

            % ---- Validate naming rules ----
            if nargin < 2 || isempty(namingRules)
                if isprop(obj,'naming_extraction_rules') && ...
                        ~isempty(obj.naming_extraction_rules) && ...
                        isfile(string(obj.naming_extraction_rules))
                    namingRules = string(obj.naming_extraction_rules);
                else
                    % Ask user to select JSON file
                    disp('Select JSON file with naming extraction rules')
                    [f,p] = uigetfile({'*.json','JSON files (*.json)'}, ...
                        'Select naming extraction rules JSON file');
                    if isequal(f,0)
                        error('Naming rules JSON file must be specified.');
                    end
                    namingRules = fullfile(p,f);
                    % Save to object property 
                    obj.naming_extraction_rules = string(namingRules);
                end

            else
                namingRules = string(namingRules);
                % Resolve relative path if helper exists
                if ~isfile(namingRules) && ismethod(obj,'resolvePath')
                    namingRules = obj.resolvePath(namingRules);
                end
                if ~isfile(namingRules)
                    error('Naming rules file not found: %s', namingRules);
                end
                % Save validated path to object property
                obj.naming_extraction_rules = namingRules;
            end
            % Enforce JSON extension
            [~,~,ext] = fileparts(namingRules);
            if ~strcmpi(ext,'.json')
                error('Naming rules must be a valid path to a .json file.');
            end
            
            % create BIDS structure out of DICOMs
            BIDS_conversion_map = dicom_to_bids(obj.DICOM_series, obj.subjectID,obj.naming_extraction_rules);
            obj.DICOM_to_BIDS_conversion_map = BIDS_conversion_map;     
        end

        function obj = convertDicomToNIfTI(obj, BIDS_map)
            % Wrapper for dicm2nii (Xiangrui Li, https://github.com/xiangruili/dicm2nii)
            % Convert DICOM sessions into NIfTIs and organizes them based on the BIDS structure
            % using dicm2nii and heuristic detection of newly created NIfTI files.
            %
            % Assumptions:
            %   - obj.DICOM_dir points to a folder that contains session subfolders
            %     (e.g., .../DICOM/preop, .../DICOM/postop, .../DICOM/plan, ...)
            %   - obj.nifti_raw is the root output folder for raw NIfTI conversion
            %
            % Behavior:
            %   - For each series under obj.DICOM_dir:
            %       * Create output folder: fullfile(obj.nifti_raw, <sessionName>)
            %       * Run dicm2nii on that series folder
            %% Input Validation
            % ---- Retrieve BIDS structure ----
            if nargin < 2 || isempty(BIDS_map)
                if ~isprop(obj,'BIDS_struct') || isempty(obj.DICOM_to_BIDS_conversion_map)
                    error("No BIDS structure found. Please run initializeBids().");
                else
                    BIDS_map = obj.DICOM_to_BIDS_conversion_map;
                end
            end

            BIDS_dcm_paths = string({BIDS_map.DicomPath}).';
            
            % ---- Validate dicm2nii ----
            if exist('dicm2nii','file') ~= 2
                error('dicm2nii not found on MATLAB path.');
            end

            % ---- Validate directories ----
            if ~isfolder(obj.DICOM_dir)
                error('DICOM_dir does not exist.');
            end

            if ~isfolder(obj.nifti_raw)
                mkdir(obj.nifti_raw);
            end

            % ---- dicm2nii preferences ----
            try
                setpref('dicm2nii_gui_para','save_json',true);
            catch
            end

            % ---- Ensure DICOM_toProcess exists ----
            if isempty(obj.DICOM_toProcess)
                obj = obj.trackDICOMs();
                if isempty(obj.DICOM_toProcess)
                    fprintf('No new DICOM series to convert.\n');
                    return
                end
            end

            nSeries = numel(obj.DICOM_toProcess);
            fprintf('Converting %d DICOM series...\n', nSeries);

            k = 1;
            %% Conversion
            while ~isempty(obj.DICOM_toProcess)
                progressbar(k, nSeries);
                seriesPath = string(obj.DICOM_toProcess(1));

                if ~isfolder(seriesPath)
                    obj = obj.markFailed(seriesPath,"Folder not found");
                    continue
                end

                BIDSidx = find(seriesPath == BIDS_dcm_paths,1);
                if isempty(BIDSidx)
                    obj = obj.markExcluded(seriesPath);
                    continue
                end

                outDir = fullfile(obj.nifti_raw, BIDS_map(BIDSidx).BIDSfolder);
                if ~isfolder(outDir)
                    mkdir(outDir);
                end

                try
                    % ---- Snapshot NIfTI files BEFORE conversion ----
                    beforeFiles = dir(fullfile(outDir,'*.nii*'));
                    beforeNames = string({beforeFiles.name}).';
                    % ---- Convert DICOM series ----
                    dicm2nii(char(seriesPath), char(outDir), 1);
                    % ---- Snapshot AFTER conversion ----
                    afterFiles = dir(fullfile(outDir,'*.nii*'));
                    afterNames = string({afterFiles.name}).';
                    % ---- Detect newly created files ----
                    newNames = setdiff(afterNames, beforeNames);
                    % Ensure column vector
                    newNames = string(newNames(:));
                    % Keep only .nii or .nii.gz
                    niiMask = endsWith(newNames, ".nii") | endsWith(newNames, ".nii.gz");
                    newNiiFiles = newNames(niiMask);
                    if isempty(newNiiFiles)
                        obj = obj.markFailed(seriesPath,'No NIfTI file produced.');
                        continue
                    end
                    % ---- Heuristic match to SeriesDescription ----
                    seriesDesc = string(BIDS_map(BIDSidx).SeriesDescription);
                    seriesDesc = strrep(seriesDesc,' ','_');
                    matchIdx = contains(newNiiFiles, seriesDesc);
                    if any(matchIdx)
                        selectedFile = newNiiFiles(find(matchIdx,1));
                    else
                        selectedFile = newNiiFiles(1);
                    end
                    oldFullPath = fullfile(outDir, selectedFile);
                    % ---- Determine extension properly ----
                    if endsWith(selectedFile,'.nii.gz')
                        ext = '.nii.gz';
                    else
                        ext = '.nii';
                    end
                    % ---- Build final BIDS filename ----
                    newBaseName = obj.buildBIDSFilename(BIDSidx);
                    newFullPath = fullfile(outDir, newBaseName + ext);
                    % ---- Rename NIfTI ----
                    movefile(oldFullPath, newFullPath);
                    % ---- Rename JSON sidecar if exists ----
                    jsonOld = replace(oldFullPath, ext, '.json');
                    if isfile(jsonOld)
                        movefile(jsonOld, fullfile(outDir, newBaseName + '.json'));
                    end
                    % ---- Mark as converted ----
                    obj = obj.markConverted(seriesPath);

                catch ME
                    obj = obj.markFailed(seriesPath, ME.message);
                    obj = obj.markExcluded(seriesPath);
                    k = k + 1;
                    continue
                end
                k = k + 1;
            end
            fprintf('DICOM conversion complete.\n'); 
            % Initialize BIDS
            obj.BIDS = initializeBIDS(obj);
        end
        
        function obj = reorientNIFTIs(obj)
            % ---- Initialize BIDS if needed ----
            if ~isprop(obj,'BIDS') || isempty(obj.BIDS)
                obj = obj.initializeBIDS();
            end

            pipeName = 'reoriented';
            reorientedDir = fullfile(obj.nifti_derivatives, pipeName);
            % ---- Verify derivative directory ----
            if isfolder(reorientedDir)
                choice = questdlg(sprintf('Folder with reoriented files already exists at "%s". \n Overwrite?', ...
                    reorientedDir), 'Confirm Overwrite', 'Yes', 'No', 'No');
                if strcmp(choice,'No')
                    disp('Reorientation cancelled by user.');
                    return;
                end
                rmdir(reorientedDir,'s');
            end

            % ---- Copy raw BIDS to derivative pipeline ----
            bids.copy_to_derivative(obj.BIDS, ...
                'pipeline_name', pipeName, ...
                'out_path', char(obj.nifti_derivatives), ...
                'unzip', true, ...
                'force', true, ...
                'skip_dep', true, ...
                'use_schema', false, ...
                'verbose', false, ...
                'tolerant', false);

            % ---- Get all NIfTI files ----
            niftiFiles = dir(fullfile(reorientedDir, '**', '*.nii'));

            if isempty(niftiFiles)
                error('No NIfTI files found in derivative folder.');
            end

            % ---- Iterate over files ----
            for i = 1:length(niftiFiles)
                filePath = fullfile(niftiFiles(i).folder, niftiFiles(i).name);
                % Extract suffix directly from filename
                [~, name, ext] = fileparts(filePath);
                tokens = regexp(name, '_([a-zA-Z0-9]+)$','tokens');
                if isempty(tokens)
                    error('Cannot determine BIDS suffix for file: %s', filePath);
                end
                suffix = tokens{1}{1};
                switch lower(suffix)
                    case {'t1w','t2w','flair','pdw','t2starw','dwi'}
                        modality = 'MRI';
                        swaplist = obj.MRI_dimSwap;
                    case {'ct'}
                        modality = 'CT';
                        swaplist = obj.CT_dimSwap;
                    otherwise
                        error('Unsupported modality "%s". Only MRI and CT are supported.', suffix);
                end

                % ---- Rotate the NIfTI file  ----
                niftiSwapDim(filePath, swaplist); % Overwrite the original file

                % ---- Rename file with desc-reoriented ----
                if contains(name,'desc-')
                    newName = regexprep(name,'[^_]desc-','desc-reoriented');
                else
                    newName = insertAfter(name, suffix, '_desc-reoriented');
                end

                newFilePath = fullfile(niftiFiles(i).folder, [newName ext]);
                % Rename the converted file
                movefile(filePath, newFilePath);
                
            end
            disp('All NIfTI files successfully reoriented.');
        end

        function obj = setOrigin(obj, niftiFolder)
            % ---- Initialize BIDS if needed ----
            if ~isprop(obj,'BIDS') || isempty(obj.BIDS)
                obj = obj.initializeBIDS();
            end

            % ---- Validate niftiFolder input ----
            if nargin < 2 || isempty(niftiFolder)
                error('niftiFolder must be specified.');
            end

            baseDir = string(obj.nifti_dir);

            if isfolder(niftiFolder)
                fullPath = string(niftiFolder);
            else
                fullPath = fullfile(baseDir, niftiFolder);
            end

            fullPath = string(fullfile(fullPath));
            if ~isfolder(fullPath)
                error(['Invalid niftiFolder: ' char(fullPath) ...
                    '. Folder must exist and be relative to obj.nifti_dir.']);
            end

            % ---- Get all NIfTI files (.nii and .nii.gz) ----
            files = dir(fullfile(fullPath, '**', '*'));
            names = string({files.name});
            mask = endsWith(names, ".nii") | endsWith(names, ".nii.gz");
            niftiFiles = files(mask);

            if isempty(niftiFiles)
                warning('No NIfTI files found.');
                return
            end

            % ---- Group files by parent folder (session level) ----
            parentFolders = unique(string({niftiFiles.folder}).');
            fprintf('Found %d sessions to process.\n', numel(parentFolders));

            % ---- Iterate session-by-session ----
            for s = 1:numel(parentFolders)
                sessionFolder = parentFolders(s);
                % Get files in this session
                sessionMask = string({niftiFiles.folder}) == sessionFolder;
                sessionFiles = niftiFiles(sessionMask);
                fprintf('\nProcessing session: %s\n', sessionFolder);

                % Track which files are done
                nFiles = numel(sessionFiles);
                originSet = false(nFiles,1);
                % Save original affines
                originalM = cell(nFiles,1);
                for i = 1:nFiles
                    fpath = fullfile(sessionFiles(i).folder, sessionFiles(i).name);
                    originalM{i} = spm_get_space(fpath);
                end

                %% ---- Loop until all files in session updated ----
                while any(~originSet)
                    idx = find(~originSet,1);
                    currentFile = fullfile(sessionFiles(idx).folder, sessionFiles(idx).name);
                    % fprintf('Reorienting file %d / %d\n', ...
                    %     sum(originSet)+1, nFiles);

                    % Launch SPM display
                    spm_image('Display', currentFile);
                    % Wait for user to finish reorientation
                    uiwait(msgbox('Perform reorientation in SPM and press OK here when done.'));
                    % Compare matrices after user action
                    for i = 1:nFiles
                        if ~originSet(i)
                            fpath = fullfile(sessionFiles(i).folder, sessionFiles(i).name);
                            newM = spm_get_space(fpath);

                            if norm(originalM{i} - newM, 'fro') > 1e-8
                                originSet(i) = true;
                                cprintf([0.9294    0.6941    0.1255],'Origin updated for: %s\n', sessionFiles(i).name);
                            end
                        end
                    end
                end

                cprintf([0.4667    0.6745    0.1882], 'Session completed: %s\n', sessionFolder);
            end

            disp('Origin was set for all images.');

        end

        function obj = alignWithinSession(obj, srcPath)
            % alignWithinSession  Rigidly aligns images within each session/modality folder (SPM coreg: estimate).
            %
            % Workflow:
            %   1) Validate srcPath (absolute or relative to obj.nifti_dir)
            %   2) Recursively discover session/modality group folders under srcPath
            %   3) For each group, prompt user to pick ONE reference image
            %      (stored in obj.referenceImages)
            %   4) Coregister (Estimate only) all other images in that group to the reference
            %   5) Print summary

            % 1) Validate srcPath
            if nargin < 2 || isempty(srcPath)
                error('srcPath must be specified.');
            end
            if ~isprop(obj,'nifti_dir') || strlength(string(obj.nifti_dir)) == 0
                error('obj.nifti_dir must be set to resolve relative srcPath.');
            end

            srcPath = string(srcPath);
            baseDir = string(obj.nifti_dir);

            if isfolder(srcPath)
                fullSrc = srcPath;
            else
                fullSrc = string(fullfile(baseDir, srcPath));
            end
            fullSrc = string(fullfile(fullSrc)); % normalize

            if ~isfolder(fullSrc)
                error('srcPath does not exist: %s', fullSrc);
            end

            % Find nifti files (.nii and .nii.gz)
            nii = dir(fullfile(fullSrc, '**', '*.nii'));
            niigz = dir(fullfile(fullSrc, '**', '*.nii.gz'));
            nTotal = numel(nii) + numel(niigz);
            if nTotal < 2
                error('srcPath must contain at least 2 NIfTI files (.nii or .nii.gz). Found %d.', nTotal);
            end

            if ~isempty(niigz)
                warning(['Found .nii.gz files. SPM may not load .nii.gz directly depending on setup. ' ...
                    'If coregistration fails, unzip them first (or run your pipeline step that unzips).']);
            end

           groups = obj.discoverNIfTIGroups(fullSrc);
            % Group definition:
            %   group folder = folder containing nifti files
            %   session = first folder name matching "ses-*", otherwise "unknown"
            %   modality = immediate folder name under session if it matches common BIDS datatypes
            % Example: .../sub-XX/ses-preop/anat/*.nii  -> session=preop, modality=anat
         

            % Print out what sessions have been found
            % summary = struct();
            % for k = 1:numel(groups)
            %     ses = string(groups(k).session);
            %     mod = string(groups(k).modality);
            %     if ~isfield(summary, ses)
            %         summary.(ses) = struct();
            %     end
            %     if ~isfield(summary.(ses), mod)
            %         summary.(ses).(mod) = 0;
            %     end
            %     summary.(ses).(mod) = summary.(ses).(mod) + numel(groups(k).files);
            % end


            % 3) Select a reference image per session/modality group
            if ~isprop(obj,'referenceImages') || isempty(obj.referenceImages)
                obj.referenceImages = struct();
            end

            % SPM init
            if exist('spm','file') ~= 2
                error('SPM not found on MATLAB path. Add SPM (e.g., SPM12) before running this.');
            end
            spm('defaults','fmri');
            spm_jobman('initcfg');

            % 4) Coregister (Estimate) others to reference
            nAligned = 0;
            nSkipped = 0;

            for k = 1:numel(groups)
                files = groups(k).files;
                ses = matlab.lang.makeValidName(groups(k).session);
                mod = matlab.lang.makeValidName(groups(k).modality);

                % if only one file in folder -> set the reference image in structure and skip
                if numel(files) < 2
                    obj.referenceImages.(ses).(mod) = files;
                    nSkipped = nSkipped + 1;
                    continue
                end

                % prompt user to choose a reference file
                [~, names, exts] = cellfun(@fileparts, cellstr(files), 'UniformOutput', false);
                fls = string(names) + string(exts);

                prompt = sprintf('Select reference for session "%s", modality "%s":\n%s', ...
                    groups(k).session, groups(k).modality, groups(k).folder);

                [sel, ok] = listdlg( ...
                    'ListString', cellstr(fls), ...
                    'ListSize',[500,300],...
                    'SelectionMode', 'single', ...
                    'PromptString', prompt, ...
                    'Name', 'Choose reference image');

                if ~ok || isempty(sel)
                    warning('No reference selected for %s/%s. Skipping this group.', groups(k).session, groups(k).modality);
                    nSkipped = nSkipped + 1;
                    continue
                end

                refFile = files(sel);

                % store reference in obj.referenceImages
                if ~isfield(obj.referenceImages, ses)
                    obj.referenceImages.(ses) = struct();
                end
                obj.referenceImages.(ses).(mod) = refFile;

                % coregister all other files to ref (estimate only)
                moveIdx = setdiff(1:numel(files), sel);
                for j = 1:numel(moveIdx)
                    srcFile = files(moveIdx(j));

                    matlabbatch = [];
                    matlabbatch{1}.spm.spatial.coreg.estimate.ref    = {char(refFile)};
                    matlabbatch{1}.spm.spatial.coreg.estimate.source = {char(srcFile)};
                    matlabbatch{1}.spm.spatial.coreg.estimate.other  = {''};

                    % Reasonable defaults for multi-contrast within-session alignment
                    matlabbatch{1}.spm.spatial.coreg.estimate.eoptions.cost_fun = 'nmi';
                    matlabbatch{1}.spm.spatial.coreg.estimate.eoptions.sep      = [4 2];
                    matlabbatch{1}.spm.spatial.coreg.estimate.eoptions.tol      = ...
                        [0.02 0.02 0.02 0.001 0.001 0.001 0.01 0.01 0.01 0.001 0.001 0.001];
                    matlabbatch{1}.spm.spatial.coreg.estimate.eoptions.fwhm     = [7 7];

                    try
                        spm_jobman('run', matlabbatch);
                        nAligned = nAligned + 1;
                    catch ME
                        warning('Coregister failed for %s -> %s: %s', srcFile, refFile, ME.message);
                    end
                end
            end

            % Done
            fprintf('Within-session alignment complete for: %s\n', fullSrc);
            fprintf('  Estimated transforms applied to %d moving images.\n', nAligned);
            fprintf('  Groups skipped (single file or no reference): %d\n', nSkipped);
        end

        function obj = coregisterToReference(obj, srcPath, reference)
            % coregisterToReference coregisters & reslices images within each session/modality folder 
            %  to overall reference.
            %
            % Workflow:
            %   1) Validate srcPath (absolute or relative to obj.nifti_dir)
            %   2) Recursively discover session/modality group folders under srcPath
            %   3) For each group, Coregister & Reslice the session reference image
            %   to overall reference (stored in obj.referenceImages) with
            %   other imaages aligned
            %   5) Print summary
            % ---- Validate srcPath ----
            if nargin < 2 || isempty(srcPath)
                error('srcPath must be specified.');
            end

            % Resolve relative/absolute path using helper
            fullSrc = obj.resolvePath(srcPath);

            % Verify existence
            if ~isfolder(fullSrc)
                error('Invalid srcPath: %s', fullSrc);
            end

            % ---- Validate or determine overall reference ----
            if nargin >= 3 && ~isempty(reference)
                reference = string(reference);
                if ~isfile(reference)
                    reference = fullfile(string(obj.nifti_dir), reference);
                end
                if ~isfile(reference)
                    error('Reference image not found: %s', reference);
                end
                obj.referenceImages.overallReference = reference;

            else
                if ~isprop(obj,'overallReference') || isempty(obj.referenceImages.overallReference)
                    disp('Select Overall subject reference in UI')
                    [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                        'Select overall reference image', ...
                        obj.dataRoot);
                    if isequal(f,0)
                        error('No reference image selected.');
                    end
                    obj.referenceImages.overallReference = string(fullfile(p,f));
                else
                    fprintf('Using existing overall reference:\n%s\n', obj.referenceImages.overallReference);
                end
            end

            overallRef = obj.referenceImages.overallReference;

            % ---- Prepare output folder ----
            fullOut = fullfile(obj.nifti_derivatives,'SPMcoreg');
            if ~isfolder(fullOut)
                mkdir(fullOut);
            end

            % ---- Discover groups ----
            fprintf('Found session/modality groups.\n');
            groups = obj.discoverNIfTIGroups(fullSrc);
            
            %% ---- Initialize SPM ----
            spm('defaults','fmri');
            spm_jobman('initcfg');

            % ---- Iterate over groups ----
            for g = 1:numel(groups)
                ses = groups(g).session;
                mod = groups(g).modality;
                files = groups(g).files;
                fprintf('\nProcessing session=%s modality=%s\n', ses, mod);
                % ---- Determine session reference ----
                if ~isfield(obj.referenceImages, ses) || ...
                        ~isfield(obj.referenceImages.(ses), mod)
                    warning('No session reference found for %s/%s. Skipping.', ses, mod);
                    continue
                end
                sessionRef = obj.referenceImages.(ses).(mod);
                % ---- Build SPM job ----
                matlabbatch = [];

                % ---- If session reference equals overall reference reslice only ----
                if string(sessionRef) == string(overallRef)
                    if numel(setdiff(files, overallRef)) == 0
                        dstDir = fullfile(fullOut, ses, mod);
                        if ~isfolder(dstDir)
                            mkdir(dstDir);
                        end
                        [~,name,ext] = fileparts(overallRef);
                        name = replace(name,"_desc-cropped","");
                        copyfile(overallRef, fullfile(dstDir, name+ext));
                        continue
                    else
                        fprintf('Session reference equals overall reference. Reslicing images to match voxel grid.\n');
                        % Reslice all images to reference grid
                        matlabbatch{1}.spm.spatial.coreg.write.ref = {char(overallRef)};
                        matlabbatch{1}.spm.spatial.coreg.write.source = cellstr(setdiff(files, overallRef));
                        matlabbatch{1}.spm.spatial.coreg.write.roptions.interp = 4;
                        matlabbatch{1}.spm.spatial.coreg.write.roptions.wrap = [0 0 0];
                        matlabbatch{1}.spm.spatial.coreg.write.roptions.mask = 0;
                        matlabbatch{1}.spm.spatial.coreg.write.roptions.prefix = 'cores_';
                    end
                else
                    % ---- Other images (already aligned to session reference) ----
                    otherImgs = setdiff(files, sessionRef);
                    % ---- Coregister ----
                    matlabbatch{1}.spm.spatial.coreg.estwrite.ref = {char(overallRef)};
                    matlabbatch{1}.spm.spatial.coreg.estwrite.source = {char(sessionRef)};
                    matlabbatch{1}.spm.spatial.coreg.estwrite.other = cellstr(otherImgs);
                    matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.cost_fun = 'nmi';
                    matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.sep = [4 2];
                    matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.tol = ...
                        [0.02 0.02 0.02 0.001 0.001 0.001 ...
                        0.01 0.01 0.01 0.001 0.001 0.001];
                    matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.fwhm = [7 7];
                    % ---- Reslice ----
                    matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.interp = 4;
                    matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.wrap = [0 0 0];
                    matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.mask = 0;
                    matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.prefix = 'cores_';
                end

                % ---- Run job ----
                try
                    spm_jobman('run', matlabbatch);
                catch ME
                    warning('Coregistration failed for %s/%s: %s', ses, mod, ME.message);
                    continue
                end

                % ---- Move outputs to output folder ----
                produced = dir(fullfile(groups(g).folder,'cores_*.nii*'));
                for i = 1:numel(produced)
                    srcFile = fullfile(produced(i).folder, produced(i).name);
                    dstDir = fullfile(fullOut, ses, mod);
                    if ~isfolder(dstDir)
                        mkdir(dstDir);
                    end
                    % Remove "_desc-cropped" from filename
                    fname = produced(i).name;
                    fname = replace(fname,"_desc-cropped","");
                    dstFile = char(fullfile(dstDir,fname));
                    movefile(srcFile, dstFile);
                end
            end
            fprintf('\nCoregistration to overall reference complete.\n');
        end

        function obj = segmentTissue(obj, referenceImage, TPM)
            % ---- Validate reference image ----
            if nargin < 2 || isempty(referenceImage)
                disp('Select reference image for segmentation in the UI')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                    'Select reference image for segmentation',...
                    obj.dataRoot);
                if isequal(f,0)
                    error('No reference image selected.');
                end
                referenceImage = fullfile(p,f);
            end
            referenceImage = string(referenceImage);
            if ~isfile(referenceImage)
                error('Reference image not found: %s', referenceImage);
            end

            % ---- Validate TPM ----
            if nargin < 3 || isempty(TPM)
                % Check if active atlas exists
                if isprop(obj,'activeAtlas') && ~isempty(obj.activeAtlas)
                    atlasName = obj.activeAtlas;
                    % Check if TPM already defined for this atlas
                    if isfield(obj.atlases, atlasName) && ...
                            isfield(obj.atlases.(atlasName),'TPM') && ...
                            strlength(obj.atlases.(atlasName).TPM) > 0
                        TPM = obj.atlases.(atlasName).TPM;
                    else
                        % Ask user to select TPM
                        [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                            sprintf('Select TPM file for atlas "%s"', atlasName),...
                            obj.dataRoot);
                        if isequal(f,0)
                            error('No TPM selected.');
                        end
                        TPM = fullfile(p,f);
                        % Store TPM in atlas structure
                        obj.atlases.(atlasName).TPM = TPM;
                    end
                else
                    error('No active atlas selected. Run obj.selectAtlas() first.');
                end
            end
            TPM = string(TPM);

            if ~isfile(TPM)
                error('TPM file not found: %s', TPM);
            end

            % ---- Initialize SPM ----
            spm('defaults','fmri');
            spm_jobman('initcfg');
            % ---- Configure segmentation batch ----
            matlabbatch = [];
            matlabbatch{1}.spm.spatial.preproc.channel.vols = {
                char(referenceImage)
                };
            matlabbatch{1}.spm.spatial.preproc.channel.biasreg = 0.001;
            matlabbatch{1}.spm.spatial.preproc.channel.biasfwhm = 60;
            matlabbatch{1}.spm.spatial.preproc.channel.write = [1 1];
            for i = 1:6
                matlabbatch{1}.spm.spatial.preproc.tissue(i).tpm = {char(TPM + "," + string(i))};
                matlabbatch{1}.spm.spatial.preproc.tissue(i).ngaus = 1;
                matlabbatch{1}.spm.spatial.preproc.tissue(i).native = [1 0];
                matlabbatch{1}.spm.spatial.preproc.tissue(i).warped = [0 0];
            end
            matlabbatch{1}.spm.spatial.preproc.warp.mrf = 1;
            matlabbatch{1}.spm.spatial.preproc.warp.cleanup = 1;
            matlabbatch{1}.spm.spatial.preproc.warp.reg = [0 0.001 0.5 0.05 0.2];
            matlabbatch{1}.spm.spatial.preproc.warp.affreg = 'mni';
            matlabbatch{1}.spm.spatial.preproc.warp.fwhm = 0;
            matlabbatch{1}.spm.spatial.preproc.warp.samp = 1;
            matlabbatch{1}.spm.spatial.preproc.warp.write = [0 0];

            % ---- Run segmentation ----
            fprintf('Running tissue segmentation...\n');
            spm_jobman('run', matlabbatch);
            % ---- Inform user ----
            fprintf('Segmentation completed.\n');

            % ---- Prepare segmentation output folder ----
            if isprop(obj,'activeAtlas') && ~isempty(obj.activeAtlas)
                segDir = fullfile(obj.nifti_derivatives,'segmentation',obj.activeAtlas);
            else
                segDir = fullfile(obj.nifti_derivatives,'segmentation','unknownAtlas');
            end
            if ~isfolder(segDir)
                mkdir(segDir);
            end

            % ---- Move segmentation outputs ----
            [p,~,~] = fileparts(referenceImage);
            segPrefixes = ["c","m","y_","BiasField"];  % tissue maps, bias corrected, deformation
            files = dir(fullfile(p,'*'));
            for i = 1:numel(files)
                fname = files(i).name;
                if any(startsWith(fname, segPrefixes)) || any(endsWith(fname,'_seg8.mat'))
                    srcFile = fullfile(files(i).folder,fname);
                    dstFile = fullfile(segDir,fname);
                    movefile(srcFile,dstFile);
                end
            end
             % ---- Inform user ----
            fprintf("Segmentation outputs moved to %s\n",segDir);
        end

        function obj = createBrainMask(obj)
            % ---- Select segmented tissue maps ----
            [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                'Select segmented tissue maps to build brain mask', ...
                'MultiSelect','on', obj.nifti_dir);

            if isequal(f,0)
                error('No tissue maps selected.');
            end
            if ischar(f)
                f = {f};
            end
            tissueFiles = fullfile(p,f);
            fprintf('Selected %d tissue maps for mask creation.\n', numel(tissueFiles));
            % ---- Load images ----
            V = spm_vol(char(tissueFiles));
            Y = spm_read_vols(V);
            % Combine tissues
            tissueSum = zeros(size(Y(:,:,:,1)));
            for i = 1:size(Y,4)
                tissueSum = tissueSum + Y(:,:,:,i);
            end
            % ---- Threshold mask ----
            threshold = 0.8;
            mask = tissueSum > threshold;

            % ---- Fill holes (3D) ----
            mask = imfill(mask,'holes');
            % ---- Convert datatype ----
            mask = uint8(mask);
            % ---- Determine output folder ----
            maskDir = fullfile(obj.nifti_derivatives,'masks');
            if ~isfolder(maskDir)
                mkdir(maskDir);
            end
            subID = obj.subjectID;
            maskName = subID + "_brain_mask.nii";
            maskPath = fullfile(maskDir,maskName);

            % ---- Write mask ----
            Vout = V(1);
            Vout.fname = char(maskPath);
            Vout.dt = [2 0]; % uint8
            spm_write_vol(Vout,mask);
            % ---- Store in class ----
            obj.brainMask = string(maskPath);
            % ---- Inform user ----
            fprintf('Brain mask created:\n%s\n', maskPath);
        end

        function obj = stripSkull(obj, brainMask)
            % ---- Validate brain mask ----
            if nargin < 2 || isempty(brainMask)
                if isprop(obj,'brainMask') && ~isempty(obj.brainMask)
                    brainMask = obj.brainMask;
                else
                    [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                        'Select brain mask', obj.nifti_derivatives);
                    if isequal(f,0)
                        error('No brain mask selected.');
                    end
                    brainMask = fullfile(p,f);
                end
            end

            brainMask = string(brainMask);

            if ~isfile(brainMask)
                error('Brain mask not found: %s', brainMask);
            end

            % ---- Load mask ----
            Vm = spm_vol(char(brainMask));
            mask = spm_read_vols(Vm);
            mask = mask > 0;

            % ---- Locate coregistered anatomical images ----
            coregDir = fullfile(obj.nifti_derivatives,'SPMcoreg');
            if ~isfolder(coregDir)
                error('SPMcoreg directory not found: %s', coregDir);
            end
            % Find anat folders
            anatFolders = dir(fullfile(coregDir,'**','anat'));
            anatFolders = anatFolders([anatFolders.isdir]);
            if isempty(anatFolders)
                warning('No anat folders found under %s', coregDir);
                return
            end

            % ---- Prepare output folder ----
            skullDir = fullfile(obj.nifti_derivatives,'skullStripped');
            if ~isfolder(skullDir)
                mkdir(skullDir);
            end
            fprintf('Starting skull stripping...\n');

            %% ---- Iterate through anat folders ----
            for k = 1:numel(anatFolders)
                srcFolder = fullfile(anatFolders(k).folder, anatFolders(k).name);
                % Preserve relative structure
                relPath = erase(srcFolder, coregDir);
                dstFolder = fullfile(skullDir, relPath);
                if ~isfolder(dstFolder)
                    mkdir(dstFolder);
                end
                niiFiles = dir(fullfile(srcFolder,'*.nii*'));
                for i = 1:numel(niiFiles)
                    srcFile = fullfile(niiFiles(i).folder, niiFiles(i).name);
                    V = spm_vol(srcFile);
                    Y = spm_read_vols(V);
                    % Apply mask
                    Y(mask == 0) = 0;
                    % ---- Build output filename ----
                    fname = niiFiles(i).name;
                    % Replace cores_ prefix if present
                    if startsWith(fname,"cores_")
                        fname = replace(fname,"cores_","skullStripped_");
                    else
                        fname = "skullStripped_" + fname;
                    end
                    outName = char(fullfile(dstFolder,fname));
                    Vout = V;
                    Vout.fname = outName;
                    spm_write_vol(Vout,Y);
                end
            end
            fprintf('Skull stripping completed.\n');
        end

        function obj = ANTs_registration(obj, fixed, moving, fixedMask, movingMask)
            % ---- Validate atlas / defaults ----
            if ~isprop(obj,'atlases') || isempty(obj.atlases) || ...
                    ~isprop(obj,'activeAtlas') || strlength(string(obj.activeAtlas)) == 0
                error('No active atlas selected. Run obj.selectAtlas() first.');
            end
            atlasName = string(obj.activeAtlas);
            if ~isfield(obj.atlases, atlasName)
                error('Active atlas "%s" not found in obj.atlases.', atlasName);
            end

            % ---- Resolve fixed image ----
            if nargin < 2 || isempty(fixed)
                if isfield(obj.atlases.(atlasName),'template') && ...
                        strlength(string(obj.atlases.(atlasName).template)) > 0
                    fixed = obj.atlases.(atlasName).template;
                else
                    [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                        sprintf('Select fixed image (template) for atlas "%s"', atlasName));
                    if isequal(f,0)
                        error('No fixed image selected.');
                    end
                    fixed = fullfile(p,f);
                    obj.atlases.(atlasName).template = string(fixed);
                end
            end
            fixed = string(fixed);
            if ~isfile(fixed)
                fixed = obj.resolvePath(fixed);
            end
            if ~isfile(fixed)
                error('Fixed image not found: %s', fixed);
            end

            % ---- Resolve moving image ----
            if nargin < 3 || isempty(moving)
                if isprop(obj,'referenceImages') && ...
                        isfield(obj.referenceImages,'skullStrippedReference') && ...
                        strlength(string(obj.referenceImages.skullStrippedReference)) > 0

                    moving = obj.referenceImages.skullStrippedReference;
                else
                    [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                        'Select moving image (default should be skull-stripped pre-op T1)');
                    if isequal(f,0)
                        error('No moving image selected.');
                    end
                    moving = fullfile(p,f);
                end
            end
            moving = string(moving);
            if ~isfile(moving)
                moving = obj.resolvePath(moving);
            end
            if ~isfile(moving)
                error('Moving image not found: %s', moving);
            end

            % ---- Resolve fixed mask ----
            if nargin < 4 || isempty(fixedMask)
                fixedMask = "NULL";
            else
                fixedMask = string(fixedMask);
                if fixedMask ~= "NULL" && ~isfile(fixedMask)
                    fixedMask = obj.resolvePath(fixedMask);
                end
                if fixedMask ~= "NULL" && ~isfile(fixedMask)
                    error('Fixed mask not found: %s', fixedMask);
                end
            end

            % ---- Resolve moving mask ----
            if nargin < 5 || isempty(movingMask)
                movingMask = "NULL";
            else
                movingMask = string(movingMask);
                if movingMask ~= "NULL" && ~isfile(movingMask)
                    movingMask = obj.resolvePath(movingMask);
                end
                if movingMask ~= "NULL" && ~isfile(movingMask)
                    error('Moving mask not found: %s', movingMask);
                end
            end

            % ---- Detect ANTs ----
            if ~isprop(obj,'ANTsPath') || isempty(string(obj.ANTsPath))
               obj.ANTsPath = specifyANTsDirectory();
            end
            antsBinary = "antsRegistration";
            if ispc
                antsBinary = antsBinary + ".exe";
            end
            antsExe = fullfile(obj.ANTsPath, antsBinary);
            if ~isfile(antsExe)
                error('Stored ANTs executable path is invalid: %s', antsExe);
            end

            % ---- Output directory ----
            outDir = fullfile(string(obj.nifti_derivatives), 'ANTs', atlasName, 'transforms');
            if ~isfolder(outDir)
                mkdir(outDir);
            end

            % ---- Build output base name ----
            [~, movingName, movingExt] = fileparts(moving);
            if strcmpi(movingExt,'.gz')
                [~, movingName, ~] = fileparts(movingName);
            end

            movingName = regexprep(movingName, '_desc-[^_]+', '');
            atlasFieldName = char(atlasName);
            outBaseName = movingName + "_desc-to" + atlasFieldName;
            outputBase  = fullfile(outDir, outBaseName);
            outputImage = outputBase + ".nii";
            outputArg = ['"[', char(outputBase), ',', char(outputImage), ']"'];

            % ---- Save transform base in object ----
            obj.atlases.(atlasName).lastTransformBase = outputBase;

            % ---- Helper inline quoting ----
            qfixed  = ['"', char(fixed), '"'];
            qmoving = ['"', char(moving), '"'];
            if fixedMask == "NULL"
                qfixedMask = 'NULL';
            else
                qfixedMask = ['"', char(fixedMask), '"'];
            end

            if movingMask == "NULL"
                qmovingMask = 'NULL';
            else
                qmovingMask = ['"', char(movingMask), '"'];
            end

            % ---- Preset parameters (precise) ----
            apref = getANTsPreset("precise");
            initializationFeature = '1';
            initreg = [' --initial-moving-transform [', qfixed, ',', qmoving, ',', initializationFeature, ']'];
            histogrammatching = '1';
            writecomposite = '0';
            maskArg = ['"[', qfixedMask, ',', qmovingMask, ']"'];

            rigidstage = [ ...
                ' --transform Rigid[', apref.rigid.gradientstep, ']', ...
                ' --metric ', apref.rigid.metric, '"[', qfixed, ',', qmoving, ',', apref.rigid.metricparams, ']"', ...
                ' --convergence ', apref.rigid.convergence, ...
                ' --shrink-factors ', apref.rigid.shrinkfactors, ...
                ' --smoothing-sigmas ', apref.rigid.smoothingsigmas, ...
                ' --masks ', maskArg ];

            affinestage = [ ...
                ' --transform Affine[', apref.affine.gradientstep, ']', ...
                ' --metric ', apref.affine.metric, '"[', qfixed, ',', qmoving, ',', apref.affine.metricparams, ']"', ...
                ' --convergence ', apref.affine.convergence, ...
                ' --shrink-factors ', apref.affine.shrinkfactors, ...
                ' --smoothing-sigmas ', apref.affine.smoothingsigmas, ...
                ' --masks ', maskArg ];

            synstage = [ ...
                ' --transform SyN[', apref.syn.gradientstep, ']', ...
                ' --metric ', apref.syn.metric, '"[', qfixed, ',', qmoving, ',', apref.syn.metricparams, ']"', ...
                ' --convergence ', apref.syn.convergence, ...
                ' --shrink-factors ', apref.syn.shrinkfactors, ...
                ' --smoothing-sigmas ', apref.syn.smoothingsigmas, ...
                ' --masks ', maskArg ];

            % ---- Build command ----
            cmd = [ ...
                '"', char(antsExe), '"', ...
                ' --verbose 1', ...
                ' --dimensionality 3', ...
                ' --float 1', ...
                ' --write-composite-transform ', writecomposite, ...
                ' --output ', outputArg, ...
                ' --interpolation Linear', ...
                ' --use-histogram-matching ', histogrammatching, ...
                initreg, ...
                rigidstage, ...
                affinestage, ...
                synstage ];

            % ---- Run command ----
            fprintf('Running ANTs registration...\n');
            fprintf('Fixed:  %s\n', fixed);
            fprintf('Moving: %s\n', moving);
            fprintf('Output: %s\n', outDir);

            if isunix
                cmd = ['bash -c ''', cmd, ''''];
            end
            [status, cmdout] = system(cmd);

            if status ~= 0
                error('ANTs registration failed:\n%s', cmdout);
            end

            fprintf('ANTs registration completed.\n');
            fprintf('Transforms written to: %s\n', outDir);
        end

        function obj = ANTs_applyTransform(obj, moving, fixed, transformsDir, outDir, inverse)
            % ---- Validate moving image ----
            if nargin < 2 || isempty(moving)
                disp('Select moving image to transform')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                    'Select moving image to transform');
                if isequal(f,0)
                    error('No moving image selected.');
                end
                moving = fullfile(p,f);
            end

            moving = string(moving);
            if ~isfile(moving)
                moving = obj.resolvePath(moving);
            end
            if ~isfile(moving)
                error('Moving image not found: %s', moving);
            end

            % ---- Validate atlas / transforms ----
            atlasName = obj.activeAtlas;
            % ---- Manual transform specification ----
            if nargin >= 4 && ~isempty(transformsDir)
                transformsDir = string(transformsDir);
                if ~isfolder(transformsDir)
                    error('Provided transforms directory does not exist: %s', transformsDir);
                end
                files = dir(transformsDir);
                names = string({files.name});
                % ---- Find transform files ----
                warpIdx    = endsWith(names, "1Warp.nii.gz");
                invwarpIdx = endsWith(names, "1InverseWarp.nii.gz");
                affineIdx  = endsWith(names, "0GenericAffine.mat");
                if ~any(warpIdx)
                    error('No file ending with "1Warp.nii.gz" found in %s', transformsDir);
                end
                if ~any(invwarpIdx)
                    error('No file ending with "1InverseWarp.nii.gz" found in %s', transformsDir);
                end
                if ~any(affineIdx)
                    error('No file ending with "0GenericAffine.mat" found in %s', transformsDir);
                end
                % ---- Build full paths ----
                warp    = fullfile(transformsDir, names(find(warpIdx,1)));
                invwarp = fullfile(transformsDir, names(find(invwarpIdx,1)));
                affine  = fullfile(transformsDir, names(find(affineIdx,1)));

            else
                if ~isfield(obj.atlases.(atlasName),'lastTransformBase')
                    error('No transforms found. Run ANTs_registration first.');
                end
                base = obj.atlases.(atlasName).lastTransformBase;
                warp    = base + "1Warp.nii.gz";
                invwarp = base + "1InverseWarp.nii.gz";
                affine  = base + "0GenericAffine.mat";
            end


            % ---- Resolve fixed image ----
            if nargin < 3 || isempty(fixed)
                if isfield(obj.atlases.(atlasName),'template')
                    fixed = obj.atlases.(atlasName).template;
                else
                    disp('Select fixed image')
                    [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                        'Select fixed image');
                    if isequal(f,0)
                        error('No fixed image selected.');
                    end
                    fixed = fullfile(p,f);
                end
            end
            fixed = string(fixed);

            % ---- Resolve output directory ----
            if nargin < 5 || isempty(outDir)
                outDir = fullfile(obj.nifti_derivatives, ...
                    "ANTs", atlasName, "warped");
            else
                outDir = obj.resolvePath(outDir);
            end
            if ~isfolder(outDir)
                mkdir(outDir);
            end

            % ---- Default inverse flag ----
            if nargin < 6 || isempty(inverse)
                inverse = false;
            end

            % ---- Detect ANTs ----
            if ~isprop(obj,'ANTsPath') || isempty(string(obj.ANTsPath))
               obj.ANTsPath = specifyANTsDirectory();
            end
            antsBinary = "antsApplyTransforms";
            if ispc
                antsBinary = antsBinary + ".exe";
            end
            antsExe = fullfile(obj.ANTsPath, antsBinary);
            if ~isfile(antsExe)
                error('Stored ANTs executable path is invalid: %s', antsExe);
            end

            % ---- Ask interpolation ----
            interpOptions = { ...
                'Linear (recommended for MRI/CT)', ...
                'NearestNeighbor (recommended for masks)', ...
                'GenericLabel (recommended for label maps)', ...
                'BSpline', ...
                'Gaussian', ...
                'CosineWindowedSinc', ...
                'WelchWindowedSinc', ...
                'HammingWindowedSinc', ...
                'LanczosWindowedSinc'};
            [idx, ok] = listdlg( ...
                'PromptString', {'Select interpolation method:', ...
                'Recommendation:', ...
                'MRI / CT → Linear', ...
                'Masks → NearestNeighbor', ...
                'Labels → GenericLabel'}, ...
                'ListSize',[250,300], ...
                'ListString', interpOptions, ...
                'SelectionMode','single');
            if ~ok
                error('Interpolation selection cancelled.');
            end

            interpMap = ["Linear","NearestNeighbor","GenericLabel", ...
                "BSpline","Gaussian","CosineWindowedSinc", ...
                "WelchWindowedSinc","HammingWindowedSinc","LanczosWindowedSinc"];

            interpolation = interpMap(idx);

            % ---- Build output filename ----
            [~,name,ext] = fileparts(moving);
            if ext == ".gz"
                [~,name,~] = fileparts(name);
                ext = ".nii.gz";
            end

            % remove previous descriptor
            name = regexprep(name,'_desc-[^_]+','');
            outName = name + "_desc-warped" + ext;
            outputImage = fullfile(outDir,outName);

            % ---- Build transform order ----
            if ~inverse
                transformStr = [ ...
                    ' -t "', char(warp), '"', ...
                    ' -t "', char(affine), '"' ];
            else
                transformStr = [ ...
                    ' -t "[', char(affine), ',1]"', ...
                    ' -t "', char(invwarp), '"' ];
            end

            % ---- Build command ----
            cmd = [ ...
                '"', char(antsExe), '"', ...
                ' -d 3', ...
                ' -i "', char(moving), '"', ...
                ' -r "', char(fixed), '"', ...
                ' -o "', char(outputImage), '"', ...
                ' -n ', char(interpolation), ...
                transformStr];
            if isunix
                cmd = ['bash -c ''', cmd, ''''];
            end

            % ---- Run command ----
            fprintf('Applying ANTs transform...\n');
            fprintf('Moving image: %s\n', moving);
            fprintf('Output image: %s\n', outputImage);
            [status, cmdout] = system(cmd);
            if status ~= 0
                error('ANTs apply transform failed:\n%s', cmdout);
            end
            fprintf('ANTs transform completed.\n');
        end

        function obj = extractSurface(obj, niftiFile, threshold)
            % ---- Validate input file ----
            if nargin < 2 || isempty(niftiFile)
                disp('Select NIfTI file for surface extraction')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                    'Select NIfTI file for surface extraction', obj.nifti_dir);
                if isequal(f,0)
                    error('No NIfTI file selected.');
                end
                niftiFile = fullfile(p,f);
            end
            % ---- Handle threshold input ----
            if nargin < 3 || isempty(threshold)
                threshold = 0.5;
            end

            % validate threshold
            if ~isnumeric(threshold) || ~isscalar(threshold) || threshold < 0
                error('Threshold must be a non-negative scalar value.');
            end

            niftiFile = string(niftiFile);
            if ~isfile(niftiFile)
                if ismethod(obj,'resolvePath')
                    niftiFile = obj.resolvePath(niftiFile);
                end
            end
            if ~isfile(niftiFile)
                error('NIfTI file not found: %s', niftiFile);
            end

            % ---- Initialize / create surface directory ----
            surfDir = fullfile(string(obj.nifti_derivatives), 'surface');
            if ~isfolder(surfDir)
                mkdir(surfDir);
            end
            % store in object if property exists or create if dynamic props are used elsewhere
            if isprop(obj,'surface_dir')
                obj.surface_dir = surfDir;
            end

            % ---- Build deterministic output name ----
            [inFolder, inName, inExt] = fileparts(niftiFile);
            if strcmpi(inExt, '.gz')
                [~, inName2, inExt2] = fileparts(inName);
                inName = inName2;
                inExt = inExt2 + ".gz"; %#ok<NASGU>
            end
            outGii = fullfile(surfDir, inName + "_surface.gii");

            % ---- Check overwrite ----
            if isfile(outGii)
                choice = questdlg(sprintf('Surface file already exists:\n%s\n\nOverwrite?', outGii), ...
                    'Overwrite surface?', 'Yes', 'No', 'No');
                if ~strcmp(choice,'Yes')
                    fprintf('Surface extraction cancelled by user.\n');
                    return
                end
                delete(outGii);
            end

            % ---- Initialize SPM ----
            if exist('spm','file') ~= 2
                error('SPM not found on MATLAB path.');
            end
            spm('defaults','fmri');
            spm_jobman('initcfg');

            % ---- Run SPM surface extraction ----
            fprintf('Extracting surface from:\n%s\n', niftiFile);
            prevDir = pwd;
            cleanupObj = onCleanup(@() cd(prevDir));
            cd(inFolder);

            matlabbatch = [];
            matlabbatch{1}.spm.util.render.extract.data   = {char(niftiFile + ",1")};
            matlabbatch{1}.spm.util.render.extract.mode   = 3;
            matlabbatch{1}.spm.util.render.extract.thresh = threshold;
            spm_jobman('run', matlabbatch);

            % ---- Find generated GIFTI file ----
            % SPM typically writes the .gii next to the input file. We search for
            % recent candidate files and pick the best match.
            giiFiles = dir(fullfile(inFolder, '*.gii'));
            if isempty(giiFiles)
                error('SPM surface extraction did not generate any .gii file.');
            end

            % Prefer files containing the input base name
            giiNames = string({giiFiles.name});
            matchIdx = find(contains(lower(giiNames), lower(inName)));

            if ~isempty(matchIdx)
                candidates = giiFiles(matchIdx);
            else
                candidates = giiFiles;
            end

            % Choose the most recently modified candidate
            [~, newestIdx] = max([candidates.datenum]);
            generatedGii = fullfile(candidates(newestIdx).folder, candidates(newestIdx).name);

            % ---- Move / rename output ----
            movefile(generatedGii, outGii, 'f');

            % ---- Store last output if property exists ----
            if isprop(obj,'lastSurface')
                obj.lastSurface = string(outGii);
            end

            % ---- Inform user ----
            fprintf('Surface extraction complete.\n');
            fprintf('Output surface saved to:\n%s\n', outGii);
        end


        %% ----------- Image Visualization Pipeline Methods ------------
        function obj = fuseCTwithMRI(obj, CT, MRI, threshold)
            % ---- Validate inputs ----
            if nargin < 2 || isempty(CT)
                disp('Select CT in the UI')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                    'Select CT image', obj.nifti_dir);
                if isequal(f,0)
                    error('CT image must be specified.');
                end
                CT = fullfile(p,f);
            end

            if nargin < 3 || isempty(MRI)
                disp('Select MRI in the UI')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, ...
                    'Select MRI image', obj.nifti_dir);
                if isequal(f,0)
                    error('MRI image must be specified.');
                end
                MRI = fullfile(p,f);
            end

            CT  = string(CT);
            MRI = string(MRI);
            if ~isfile(CT)
                error('CT image not found: %s', CT);
            end
            if ~isfile(MRI)
                error('MRI image not found: %s', MRI);
            end

            % ---- Threshold ----
            if nargin < 4 || isempty(threshold)
                threshold = 1000;
            end

            % ---- Load volumes ----
            fprintf('Loading CT and MRI...\n');
            Vct  = spm_vol(char(CT));
            Yct  = spm_read_vols(Vct);
            Vmri = spm_vol(char(MRI));
            Ymri = spm_read_vols(Vmri);

            % ---- Verify dimensions ----
            if any(size(Yct) ~= size(Ymri))
                error('CT and MRI dimensions differ. Images must be coregistered.');
            end

            % % ---- Threshold-based fusion ----
            % fprintf('Applying CT threshold fusion...\n');
            % fused = Ymri;
            % mask = Yct > threshold;
            % fused(mask) = Ymri(mask) + 0.5 .* Yct(mask);

            % ---- Scale CT intensities ----
            fprintf('Scaling CT intensities...\n');
            ctScaled = (Yct - threshold) ./ (max(Yct(:)) - threshold);
            ctScaled(ctScaled < 0) = 0;
            % ---- Apply fusion ----
            fused = Ymri;
            mask = Yct > threshold;
            fused(mask) = Ymri(mask) + 0.8 .* ctScaled(mask) .* max(Ymri(:));

            % ---- Output directory ----
            fusedDir = fullfile(obj.nifti_derivatives,'fused');
            if ~isfolder(fusedDir)
                mkdir(fusedDir);
            end

            % ---- Derive output name ----
            [~,ctName]  = fileparts(CT);
            [~,mriName] = fileparts(MRI);

            % remove previous descriptors
            ctName  = 'postop-CT'; %regexprep(ctName,'_desc-[^_]+','');
            mriName = 'preop-MRI'; %regexprep(mriName,'_desc-[^_]+','');

            outName = mriName + "_" + ctName + "_fused.nii";
            outFile = fullfile(fusedDir,outName);

            % ---- Write fused volume ----
            Vout = Vmri;
            Vout.fname = char(outFile);
            spm_write_vol(Vout,fused);

            % ---- Inform user ----
            fprintf('Fusion completed.\n');
            fprintf('Output written to:\n%s\n', outFile);
        end

        function obj = DBS_parse(obj, fusedImg)
            % ---- Validate inputs ----
            if nargin < 2 || isempty(fusedImg)
                disp('Select fused Image')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, 'Select fused image', obj.nifti_dir);
                if isequal(f,0), error('Fused image required'); end
                fusedImg = fullfile(p,f);
            end

            fusedImg = string(fusedImg);
            if ~isfile(fusedImg), error('Fused image not found'); end

            % ---- Check DBS tool ----
            dbsPaths = strsplit(path, pathsep);
            hasDBS = any(contains(dbsPaths, 'dbs_parse'));
            if ~hasDBS
                error('dbs_parse folder not found in MATLAB path. Please add it.');
            end

            % ---- Create working directory ----
            workDir = fullfile(obj.nifti_derivatives, 'DBSreslice');
            obj.DBSreslice_dir = workDir;
            if ~isfolder(workDir)
                mkdir(workDir);
            end

            % ---- Copy files ----
            [~, fusedName, fusedExt] = fileparts(fusedImg);
            if fusedExt == ".gz"
                [~, fusedName, ext2] = fileparts(fusedName);
                fusedExt = ext2 + ".gz";
            end
            fusedLocal = fullfile(workDir, fusedName + fusedExt);
            copyfile(fusedImg, fusedLocal);

            % ---- Change directory ----
            prevDir = pwd;
            cd(workDir);

            % ---- Launch DBS parse UI ----
            fprintf('Launching DBS parsing UI...\n');
            figsBefore = findall(0,'Type','figure');
            kjm_DBS_parse2();
            pause(1); % allow the GUI to initialize

            figsAfter = findall(0,'Type','figure');
            newFig = setdiff(figsAfter, figsBefore);

            fprintf('Select the anatomical points.\n');
            fprintf('Close the DBS window when finished to resume the program...\n');

            if isempty(newFig)
                warning('DBS_parse GUI figure could not be identified automatically.');
                uiwait(msgbox('Complete DBS_parse, close its figure, then press OK to continue.', ...
                    'DBS_parse'));
            else
                % Wait until all figures created by DBS_parse are closed.
                for iFig = 1:numel(newFig)
                    if isgraphics(newFig(iFig))
                        waitfor(newFig(iFig));
                    end
                end
            end

            fprintf('DBS annotation step completed.\n');
            fprintf('Outputs stored in: %s\n', workDir);

            % ---- Restore directory ----
            cd(prevDir);
            fprintf('DBS parsing complete.\n');
            fprintf('Rename generated files before the next step if required.\n');
        end

        function obj = DBS_reslice_and_aggregate(obj, subMRI, rideAlongImages)
            % ---- Validate DBSreslice_dir ----
            if ~isprop(obj,'DBSreslice_dir') || isempty(obj.DBSreslice_dir)
                error('Please RUN the DBS_parse() first');
            end
            DBSreslice_path = obj.DBSreslice_dir;

            % ---- Validate MRI ----
            if nargin < 2 || isempty(subMRI)
                disp('Select subject MRI in alignment with fused Image to be resliced')
                [f,p] = uigetfile({'*.nii;*.nii.gz'}, 'Select subject MRI', obj.nifti_dir);
                if isequal(f,0), error('MRI required'); end
                subMRI = fullfile(p,f);
            end

            subMRI = string(subMRI);
            % ---- Ride along ----
            if nargin < 3
                rideAlongImages = {};
            end
            if ischar(rideAlongImages) || isstring(rideAlongImages)
                rideAlongImages = cellstr(rideAlongImages);
            end

            % ---- Locate DBS outputs ----
            acpcFile = dir(fullfile(DBSreslice_path, '*_acpc.nii'));
            dbsFiles = dir(fullfile(DBSreslice_path, '*_dbs_*.nii'));
            if isempty(acpcFile) || isempty(dbsFiles)
                error('DBS outputs not found. Run DBS_parse() first.');
            end
            acpcPath = fullfile(acpcFile(1).folder, acpcFile(1).name);

            % ---- Copy MRI into DBSreslice ----
            [~, mriName, mriExt] = fileparts(subMRI);
            if mriExt == ".gz"
                [~, mriName2, ext2] = fileparts(mriName);
                mriName = mriName2;
                mriExt = ext2 + ".gz";
            end
            mriLocal = fullfile(DBSreslice_path, mriName + mriExt);
            copyfile(subMRI, mriLocal);

            % ---- Copy rideAlong ----
            rideLocal = {};
            for i = 1:numel(rideAlongImages)
                f = string(rideAlongImages{i});
                [~, name, ext] = fileparts(f);
                if ext == ".gz"
                    [~, name2, ext2] = fileparts(name);
                    name = name2;
                    ext = ext2 + ".gz";
                end
                dst = fullfile(DBSreslice_path, name + ext);
                copyfile(f, dst);
                rideLocal{end+1} = char(dst); %#ok<AGROW>
            end

            % ---- Initialize SPM ----
            spm('defaults','fmri');
            spm_jobman('initcfg');

            interpolation = 4; % 0 -NN; 4-4th spline
            separation = [4 2]; % separation

            % ---- Step 1: ACPC reslice ----
            fprintf('Reslicing MRI to ACPC space...\n');
            matlabbatch = [];
            matlabbatch{1}.spm.spatial.coreg.estwrite.ref = {char(acpcPath)};
            matlabbatch{1}.spm.spatial.coreg.estwrite.source = {char(mriLocal)};
            if ~isempty(rideLocal)
                matlabbatch{1}.spm.spatial.coreg.estwrite.other = rideLocal;
            end
            matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.sep = separation;
            matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.cost_fun = 'nmi';
            matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.interp = interpolation;
            matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.prefix = char(obj.subjectID + "_acpc_");
            spm_jobman('run', matlabbatch);

            % ---- Step 2: DBS reslice ----
            fprintf('Reslicing MRI to DBS trajectories...\n');

            dbsSides = {};
            for i = 1:numel(dbsFiles)
                dbsPath = fullfile(dbsFiles(i).folder, dbsFiles(i).name);
                tokens = regexp(dbsFiles(i).name,'_dbs_(\w+)','tokens');
                if isempty(tokens)
                    side = "unknown";
                else
                    side = string(tokens{1}{1});
                end
                dbsSides{end+1} = side; %#ok<AGROW>
                matlabbatch = [];
                matlabbatch{1}.spm.spatial.coreg.estwrite.ref = {char(dbsPath)};
                matlabbatch{1}.spm.spatial.coreg.estwrite.source = {char(mriLocal)};
                if ~isempty(rideLocal)
                    matlabbatch{1}.spm.spatial.coreg.estwrite.other = rideLocal;
                end
                matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.sep = separation;
                matlabbatch{1}.spm.spatial.coreg.estwrite.eoptions.cost_fun = 'nmi';
                matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.interp = interpolation;
                matlabbatch{1}.spm.spatial.coreg.estwrite.roptions.prefix = char(obj.subjectID + "_dbs_" + side + "_");
                spm_jobman('run', matlabbatch);
            end
            fprintf('DBS reslicing complete.\n');

            % ---- Step 3: Aggregation ----
            fprintf('Aggregating resliced images...\n');
            aggDir = fullfile(obj.nifti_derivatives,'DBSreslice','aggregates',obj.subjectID);
            if ~isfolder(aggDir)
                mkdir(aggDir);
            end

            dbsMatFiles = dir(fullfile(DBSreslice_path, '*_dbs_*.mat'));
            % Keep only those that do NOT contain "locsACPC"
            mask = ~contains(string({dbsMatFiles.name}), "locsACPC");
            dbsMatFiles = dbsMatFiles(mask);
            for m = 1:numel(dbsMatFiles)
                matPath = fullfile(dbsMatFiles(m).folder, dbsMatFiles(m).name);
                load(matPath); % loads data_dbs
                tokens = regexp(dbsMatFiles(m).name,'_dbs_(\w+)','tokens');
                if isempty(tokens)
                    side = "unknown";
                else
                    side = string(tokens{1}{1});
                end
                aggregates = struct();
                aggregates.data_dbs = data_dbs;
                % find resliced MRI
                reslicedFiles = dir(fullfile(DBSreslice_path, obj.subjectID + "_dbs_" + side + "_*.nii*"));
                for k = 1:numel(reslicedFiles)
                    fpath = fullfile(reslicedFiles(k).folder, reslicedFiles(k).name);
                    V = spm_vol(fpath);
                    Y = spm_read_vols(V);
                    fname = erase(reslicedFiles(k).name,'.nii');
                    fname = matlab.lang.makeValidName(fname);
                    aggregates.(fname) = Y;
                end
                save(fullfile(aggDir, obj.subjectID + "_aggregate_dbs_" + side + ".mat"), 'aggregates');
            end
            fprintf('Aggregation complete.\n');
            fprintf('Outputs stored in: %s\n', DBSreslice_path);

        end
        
        function mr_slices = DBS_prepare_for_plotting(obj, aggregate_folder)
            % ---- Validate aggregate folder ----
            if nargin < 2 || isempty(aggregate_folder)
                aggregate_folder = uigetdir(obj.nifti_derivatives, ...
                    'Select DBS aggregate folder');
                if isequal(aggregate_folder,0)
                    error('No aggregate folder selected.');
                end
            end

            aggregate_folder = string(aggregate_folder);
            if ~isfolder(aggregate_folder)
                error('Aggregate folder not found: %s', aggregate_folder);
            end

            % ---- Find aggregate files ----
            dbsMatFiles = dir(fullfile(aggregate_folder, '*_aggregate_dbs_*.mat'));
            if isempty(dbsMatFiles)
                error('No aggregate DBS files found in %s', aggregate_folder);
            end

            % ---- Initialize outputs ----
            mr_slices = struct();
            cor_slices = struct([]);
            sag_slices = struct([]);
            x_offset = 0;
            y_offset = 0;
            z_offset = 0;

            dbs_ang_cor = nan(1, numel(dbsMatFiles));
            dbs_ang_sag = nan(1, numel(dbsMatFiles));
            x_trackoffset_all = nan(1, numel(dbsMatFiles));
            y_trackoffset_all = nan(1, numel(dbsMatFiles));

            % ---- Iterate over DBS sides ----
            for q = 1:numel(dbsMatFiles)
                aggregate_file = fullfile(dbsMatFiles(q).folder, dbsMatFiles(q).name);
                tokens = regexp(dbsMatFiles(q).name, '_dbs_(\w+)', 'tokens');
                if isempty(tokens)
                    dbs_side = "unknown";
                else
                    dbs_side = string(tokens{1}{1});
                end

                % ---- Load aggregate file ----
                S = load(aggregate_file);
                if ~isfield(S, 'aggregates')
                    error('Aggregate file does not contain variable "aggregates": %s', aggregate_file);
                end

                aggregates = S.aggregates;
                if ~isfield(aggregates, 'data_dbs')
                    error('Aggregate file missing "aggregates.data_dbs": %s', aggregate_file);
                end

                % ---- Get everything into usable form ----
                bmat = aggregates.data_dbs.brain_info.mat;
                bvol = aggregates.data_dbs.brain_vol;
                if ~isfield(aggregates.data_dbs, 'dbs')
                    error('Aggregate file missing "aggregates.data_dbs.dbs": %s', aggregate_file);
                end

                dbs = vox2pos(bmat, aggregates.data_dbs.dbs);
                % x: vector of x-values in mm corresponding to the first dimension of V (left-->right)
                x = (1:size(bvol,1)).' * bmat(1,1) + bmat(1,4);
                % y: vector of y-values in mm corresponding to the second dimension of V (posterior-->anterior)
                y = (1:size(bvol,2)).' * bmat(2,2) + bmat(2,4);
                 % z: vector of z-values in mm corresponding to the third dimension of V (inferior-->superior)
                z = (1:size(bvol,3)).' * bmat(3,3) + bmat(3,4);

                % ---- Fused volume ----
                mr_fuse = bvol; %#ok<NASGU>

                % ---- DBS angles ----
                % principal component of clicked DBS points
                [pc_vecs, ~, pc_vals] = pca(dbs);
                dbsAxis = pc_vecs(:,find(max(abs(pc_vals))));

                dbs_ang_cor(q) = atan(dbsAxis(1) / dbsAxis(3));
                dbs_ang_sag(q) = atan(dbsAxis(2) / dbsAxis(3));

                % ---- Extract MRI fields from aggregate ----
                mrtypes = fieldnames(aggregates);
                mrtypes(strcmp(mrtypes, 'data_dbs')) = [];

                if isempty(mrtypes)
                    warning('No MRI fields found in aggregate file: %s', aggregate_file);
                    continue
                end

                % ---- Determine track offset from side ----
                switch upper(char(dbs_side))
                    case 'L'
                        x_trackoffset = -2;
                        y_trackoffset = 0;
                    case 'R'
                        x_trackoffset = 2;
                        y_trackoffset = 0;
                    otherwise
                        x_trackoffset = 0;
                        y_trackoffset = 0;
                end

                x_trackoffset_all(q) = x_trackoffset;
                y_trackoffset_all(q) = y_trackoffset;

                % ---- Slice extraction ----
                yIdx = floor(abs(bmat(2,4) / bmat(2,2))) + round(y_trackoffset - y_offset);
                xIdx = floor(abs(bmat(1,4) / bmat(1,1))) + round(x_trackoffset - x_offset);

                % bounds check
                yIdx = max(1, min(size(bvol,2), yIdx));
                xIdx = max(1, min(size(bvol,1), xIdx));

                for k = 1:numel(mrtypes)
                    mrField = mrtypes{k};
                    mrVol = aggregates.(mrField);
                    % coronal slice
                    cor_im = squeeze(mrVol(:, yIdx, :));
                    % sagittal slice
                    sag_im = squeeze(mrVol(xIdx, :, :));
                    % normalize
                    if max(cor_im(:)) > 0
                        cor_im = cor_im ./ max(cor_im(:));
                    end
                    if max(sag_im(:)) > 0
                        sag_im = sag_im ./ max(sag_im(:));
                    end

                    % label
                    mritype = mrField;

                    cor_slices(k,q).im_slice = cor_im;
                    sag_slices(k,q).im_slice = sag_im;
                    cor_slices(k,q).label = char(mritype);
                    sag_slices(k,q).label = char(mritype);
                    cor_slices(k,q).x_trackoffset = x_trackoffset;
                    cor_slices(k,q).y_trackoffset = y_trackoffset;
                    sag_slices(k,q).x_trackoffset = x_trackoffset;
                    sag_slices(k,q).y_trackoffset = y_trackoffset;
                    cor_slices(k,q).dbs_side = char(dbs_side);
                    sag_slices(k,q).dbs_side = char(dbs_side);
                end
            end

            % ---- Wrap for export ----
            mr_slices.cor_slices = cor_slices;
            mr_slices.sag_slices = sag_slices;

            mr_slices.dbs_ang_cor = dbs_ang_cor;
            mr_slices.dbs_ang_sag = dbs_ang_sag;

            mr_slices.x = x;
            mr_slices.y = y;
            mr_slices.z = z;

            mr_slices.x_offset = x_offset;
            mr_slices.y_offset = y_offset;
            mr_slices.z_offset = z_offset;

            mr_slices.x_trackoffset = x_trackoffset_all;
            mr_slices.y_trackoffset = y_trackoffset_all;

            mr_slices.aggregate_folder = char(aggregate_folder);
        end

    end
end