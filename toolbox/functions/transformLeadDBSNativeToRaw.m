function [Praw, Tused] = transformLeadDBSNativeToRaw(Pnative, transformMat, useInverse)
% transformLeadDBSNativeToRaw  Transform Lead-DBS native-space points into raw-space points.
%
% Inputs
%   Pnative      : Nx3 matrix of points in Lead-DBS native world/mm space
%   transformMat : either
%                  - 4x4 numeric transform matrix, or
%                  - path to a .mat file containing the transform
%   useInverse   : optional logical, default = false
%                  false -> use T
%                  true  -> use inv(T)
%
% Outputs
%   Praw         : Nx3 matrix of transformed points in raw world/mm space
%   Tused        : 4x4 matrix actually applied
%
% Notes
%   This helper assumes the transform maps between the two world spaces.
%   If alignment is wrong, try toggling useInverse.

    %% ---- Validate inputs ----
    if nargin < 2 || isempty(Pnative) || isempty(transformMat)
        error('Pnative and transformMat are required.');
    end

    if nargin < 3 || isempty(useInverse)
        useInverse = false;
    end

    if ~isnumeric(Pnative) || size(Pnative,2) ~= 3
        error('Pnative must be an Nx3 numeric matrix.');
    end

    %% ---- Load / resolve transform ----
    if isnumeric(transformMat)
        T = transformMat;
    else
        transformMat = string(transformMat);

        if ~isfile(transformMat)
            error('Transform file not found: %s', transformMat);
        end

        S = load(transformMat);

        % Try common variable names first
        if isfield(S, 'tmat')
            T = S.tmat;
        elseif isfield(S, 'mat')
            T = S.mat;
        else
            % fallback: first 4x4 numeric variable
            fn = fieldnames(S);
            T = [];
            for i = 1:numel(fn)
                v = S.(fn{i});
                if isnumeric(v) && isequal(size(v), [4 4])
                    T = v;
                    break
                end
            end
            if isempty(T)
                error('No 4x4 transform matrix found in file: %s', transformMat);
            end
        end
    end

    if ~isnumeric(T) || ~isequal(size(T), [4 4])
        error('Transform must be a 4x4 numeric matrix.');
    end

    %% ---- Select transform direction ----
    if useInverse
        Tused = inv(T);
    else
        Tused = T;
    end

    %% ---- Apply transform ----
    Pnative_h = [Pnative, ones(size(Pnative,1),1)];
    Praw_h = (Tused * Pnative_h.').';
    Praw = Praw_h(:,1:3);

end