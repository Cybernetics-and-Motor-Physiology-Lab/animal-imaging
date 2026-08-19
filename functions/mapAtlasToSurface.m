function [vertex_labels, vertex_dist] = mapAtlasToSurface(surface, atlasCoords, atlasValues, allowDist)
    % mapAtlasToSurface  Assign nearest atlas label to each surface vertex.
    %
    % Inputs
    %   surface.vertices : N x 3 matrix of surface vertex coordinates
    %   atlasCoords      : M x 3 matrix of atlas voxel coordinates in mm/world space
    %   atlasValues      : M x 1 vector of atlas label values
    %   allowDist        : maximum allowed distance in mm (default = 5)
    %
    % Outputs
    %   vertex_labels    : N x 1 vector of assigned atlas labels (NaN if no match)
    %   vertex_dist      : N x 1 distance to assigned atlas voxel
    
    % ---- Validate inputs ----
    if nargin < 4 || isempty(allowDist)
        allowDist = 5;
    end
    
    % if ~isstruct(surface) || ~isfield(surface,'vertices')
    %     error('surface must be a struct containing field "vertices".');
    % end
    
    if size(surface.vertices,2) ~= 3
        error('surface.vertices must be N x 3.');
    end
    
    if size(atlasCoords,2) ~= 3
        error('atlasCoords must be M x 3.');
    end
    
    if size(atlasCoords,1) ~= numel(atlasValues)
        error('atlasCoords and atlasValues must have matching number of rows.');
    end
    
    % ---- Initialize outputs ----
    nVert = size(surface.vertices,1);
    vertex_labels = nan(nVert,1);
    vertex_dist   = nan(nVert,1);
    
    % ---- Nearest-neighbor assignment ----
    % Requires Statistics and Machine Learning Toolbox
    try
        idx = knnsearch(atlasCoords, surface.vertices);
        d = sqrt(sum((surface.vertices - atlasCoords(idx,:)).^2, 2));
        valid = d <= allowDist;
        vertex_labels(valid) = atlasValues(idx(valid));
        vertex_dist(valid)   = d(valid);
    
    catch
        % Fallback if knnsearch is unavailable
        atlasCoordsT = atlasCoords.';
        for iVert = 1:nVert
            dist2 = (surface.vertices(iVert,1) - atlasCoordsT(1,:)).^2 + ...
                (surface.vertices(iVert,2) - atlasCoordsT(2,:)).^2 + ...
                (surface.vertices(iVert,3) - atlasCoordsT(3,:)).^2;
    
            [minDist2, idx] = min(dist2);
    
            if minDist2 <= allowDist^2
                vertex_labels(iVert) = atlasValues(idx);
                vertex_dist(iVert)   = sqrt(minDist2);
            end
        end
    end
end