function vertexTable = mapVertexLabelsToAtlasTable(atlasTable, vertex_labels)
% mapVertexLabelsToAtlasTable  Assign atlas metadata to each surface vertex.
%
% Inputs
%   atlasTable     : table returned by parseJohnsonAtlasLabels (or any table
%                    with at least variables: code, name, abbr, lobe)
%   vertex_labels  : N x 1 vector of atlas label values assigned to vertices
%
% Output
%   vertexTable    : table with one row per vertex and variables:
%                    vertex_index, label_code, name, abbr, lobe, matched

    %% ---- Validate inputs ----
    if ~istable(atlasTable)
        error('atlasTable must be a table.');
    end

    requiredVars = {'code','name','abbr','lobe'};
    if ~all(ismember(requiredVars, atlasTable.Properties.VariableNames))
        error('atlasTable must contain variables: code, name, abbr, lobe');
    end

    if ~isnumeric(vertex_labels) && ~islogical(vertex_labels)
        error('vertex_labels must be numeric or logical.');
    end

    vertex_labels = vertex_labels(:);
    nVert = numel(vertex_labels);

    %% ---- Initialize outputs ----
    vertex_index = (1:nVert).';
    label_code   = vertex_labels;

    nameCol    = repmat("n/a", nVert, 1);
    abbrCol    = repmat("n/a", nVert, 1);
    lobeCol    = repmat("n/a", nVert, 1);
    matchedCol = false(nVert, 1);

    atlasCodes = atlasTable.code;

    %% ---- Assign metadata per unique label ----
    validMask = ~isnan(vertex_labels);
    uniqueLabels = unique(vertex_labels(validMask));

    for i = 1:numel(uniqueLabels)
        thisCode = uniqueLabels(i);

        tIdx = find(atlasCodes == thisCode, 1);

        if ~isempty(tIdx)
            vMask = vertex_labels == thisCode;

            nameCol(vMask) = string(atlasTable.name(tIdx));
            abbrCol(vMask) = string(atlasTable.abbr(tIdx));
            lobeCol(vMask) = string(atlasTable.lobe(tIdx));
            matchedCol(vMask) = true;
        end
    end

    %% ---- Build output table ----
    vertexTable = table( ...
        vertex_index, label_code, nameCol, abbrCol, lobeCol, matchedCol, ...
        'VariableNames', {'vertex_index','label_code','name','abbr','lobe','matched'});

end