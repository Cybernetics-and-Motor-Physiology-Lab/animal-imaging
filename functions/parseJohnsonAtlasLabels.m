function atlasTable = parseJohnsonAtlasLabels(atlas_labels, refTable)
% parseJohnsonAtlasLabels  Parse Johnson atlas XML labels and match them to a reference table.
%
% Inputs
%   atlas_labels : path to Johnson XML label file
%   refTable     : path to reference CSV/XLS/TXT table, or an already loaded table
%
% Output
%   atlasTable   : table with columns
%                  code, raw_name, name, hemi, csv_name, abbr, lobe, matched
% Created by: Dora Hermes & Kai Miller
% Adapted: Max van den Boom (Cybernetics and Motor Physiology Lab, Mayo Clinic, Rochester MN)
% Modified into function: Frederik Lampert
    %% ---- Validate inputs ----
    if nargin < 1 || isempty(atlas_labels)
        disp('Select Johnson atlas XML label file')
        [f,p] = uigetfile({'*.xml','XML label file'}, 'Select Johnson atlas XML label file');
        if isequal(f,0)
            error('No atlas XML label file selected.');
        end
        atlas_labels = fullfile(p,f);
    end

    if nargin < 2 || isempty(refTable)
        disp('Select Johnson atlas XML label file')
        [f,p] = uigetfile({'*.csv;*.xlsx;*.txt','Reference table'}, 'Select reference table');
        if isequal(f,0)
            error('No reference table selected.');
        end
        refTable = fullfile(p,f);
    end

    atlas_labels = string(atlas_labels);
    if ~isfile(atlas_labels)
        error('Atlas XML label file not found: %s', atlas_labels);
    end

    if istable(refTable)
        Tref = refTable;
    else
        refTable = string(refTable);
        if ~isfile(refTable)
            error('Reference table not found: %s', refTable);
        end
        Tref = readtable(refTable);
    end

    % ---- Extract required reference columns once ----
    if ~all(ismember({'FullName','Abbrev_','Lobe'}, Tref.Properties.VariableNames))
        error('Reference table must contain variables: FullName, Abbrev_, Lobe');
    end

    refFullName = string(Tref.FullName);
    refAbbr     = string(Tref.Abbrev_);
    refLobe     = string(Tref.Lobe);

    % ---- Parse XML ----
    tree = xml2struct(char(atlas_labels));

    % Configurable path to label container
    labelContainer = tree.atlas.data.label;

    % Normalize label container to a cell array of label nodes
    if iscell(labelContainer)
        labelNodes = labelContainer;
    else
        labelFields = fieldnames(labelContainer);
        labelNodes = cell(1,numel(labelFields));
        for i = 1:numel(labelFields)
            labelNodes{i} = labelContainer.(labelFields{i});
        end
    end

    nLabel = numel(labelNodes);

    % ---- Preallocate outputs ----
    codeCol     = nan(nLabel,1);
    rawNameCol  = strings(nLabel,1);
    nameCol     = strings(nLabel,1);
    hemiCol     = strings(nLabel,1);
    csvNameCol  = strings(nLabel,1);
    abbrCol     = strings(nLabel,1);
    lobeCol     = strings(nLabel,1);
    matchedCol  = false(nLabel,1);

    % ---- Johnson-specific typo corrections ----
    typoFrom = ["osyvlia","signmoide","speni"];
    typoTo   = ["osylvia","sigmoide","spleni"];

    % ---- Iterate through labels ----
    for iLabel = 1:nLabel

        ll = labelNodes{iLabel};

        % Dynamic field extraction for label node
        llFields = fieldnames(ll);

        % Code
        if isfield(ll,'Attributes') && isfield(ll.Attributes,'index')
            code = str2double(ll.Attributes.index);
        else
            error('Could not find Attributes.index for label %d.', iLabel);
        end
        codeCol(iLabel) = code;

        % Raw label text
        if isfield(ll,'Text')
            rawText = string(ll.Text);
        else
            rawText = "";
        end
        rawNameCol(iLabel) = rawText;

        % Johnson assumption:
        % first label is background / no hemi
        % subsequent labels end with hemi suffix character
        if iLabel == 1
            cleanName = rawText;
            hemi = "";
        else
            if strlength(rawText) >= 2
                cleanName = extractBefore(rawText, strlength(rawText) - 1);
                hemi = extractAfter(rawText, strlength(rawText) - 1);
            else
                cleanName = rawText;
                hemi = "";
            end
        end

        % Trim and correct known typos
        cleanName = strtrim(cleanName);
        hemi = strtrim(hemi);

        for k = 1:numel(typoFrom)
            cleanName = replace(cleanName, typoFrom(k), typoTo(k));
        end

        nameCol(iLabel) = cleanName;
        hemiCol(iLabel) = hemi;

        % ---- Normalize for lookup ----
        lookupName = lower(cleanName);
        lookupName = strrep(lookupName, 'gyrus ', '');
        lookupName = strrep(lookupName, ' gyrus', '');

        % First pass
        tIndex = find(strcmp(lower(refFullName), lookupName));

        % Second pass: prepend "area "
        if numel(tIndex) ~= 1
            tIndex = find(strcmp(lower(refFullName), "area " + lookupName));
        end

        % Third pass: fissure -> fissurae
        lookupName2 = strrep(lookupName, 'fissure', 'fissurae');
        if numel(tIndex) ~= 1
            tIndex = find(strcmp(lower(refFullName), lookupName2));
        end
        if numel(tIndex) ~= 1
            tIndex = find(strcmp(lower(refFullName), "area " + lookupName2));
        end

        % Fourth pass: deliberately allow legacy spelling swap rae -> rea
        lookupName3 = strrep(lookupName2, 'rae', 'rea');
        if numel(tIndex) ~= 1
            tIndex = find(strcmp(lower(refFullName), lookupName3));
        end
        if numel(tIndex) ~= 1
            tIndex = find(strcmp(lower(refFullName), "area " + lookupName3));
        end

        %% ---- Assign metadata ----
        if numel(tIndex) == 1
            csvNameCol(iLabel) = refFullName(tIndex);
            abbrCol(iLabel)    = refAbbr(tIndex);

            thisLobe = refLobe(tIndex);
            thisLobe = replace(thisLobe, "Occiptal", "Occipital");
            lobeCol(iLabel) = thisLobe;

            matchedCol(iLabel) = true;
        else
            csvNameCol(iLabel) = "n/a";
            abbrCol(iLabel)    = "n/a";
            lobeCol(iLabel)    = "n/a";
            matchedCol(iLabel) = false;
        end
    end

    % ---- Output table ----
    atlasTable = table( ...
        codeCol, rawNameCol, nameCol, hemiCol, csvNameCol, abbrCol, lobeCol, matchedCol, ...
        'VariableNames', {'code','raw_name','name','hemi','csv_name','abbr','lobe','matched'});

end