function sag_sliceplot_rb(mr_slices, measure_depths, plot_wts, im_zoom, mr_clims, track_nums)
% sag_sliceplot_rb  Plot sagittal DBS-aligned slices using tiledlayout.
%
% This function visualizes sagittal slices stored in `mr_slices.sag_slices`
% and overlays measurement locations and optional weights for one or more
% DBS tracks.
%
% Inputs
%   mr_slices      struct
%       Structure containing at least:
%         - sag_slices      : M x N struct array of image slices
%         - y               : vector of y coordinates (mm)
%         - z               : vector of z coordinates (mm)
%         - dbs_ang_sag     : scalar or vector of sagittal lead angles (rad)
%         - z_offset        : implant depth offset
%         - y_offset        : y offset
%         - y_trackoffset   : vector of track offsets in y
%
%   measure_depths numeric vector
%       Electrode/contact depths to plot relative to the lead tip.
%
%   plot_wts       numeric vector or matrix
%       Values to overlay using sv_weight_plot. Size should be:
%         [numel(measure_depths) x numel(track_nums)]
%       If a column vector is provided and only one track is requested, it
%       will be reshaped automatically.
%
%   im_zoom        logical | char | string
%       Zoom behavior:
%         true  / 'y' / "y"  -> zoom around measurement sites
%         false / 'n' / "n"  -> show full slice
%
%   mr_clims       struct array, optional
%       Contrast limits for MRI types. Expected fields:
%         - name   : MRI label, e.g. 'T1', 'T2', 'fuse'
%         - clims  : [min max]
%       Pass [] to skip custom contrast scaling.
%
%   track_nums     numeric vector, optional
%       Track indices to overlay. The background slices are taken from the
%       first requested track, consistent with the legacy behavior.
%
% Notes
%   - This version uses `tiledlayout` instead of `tight_subplot`.
%   - It preserves the legacy behavior of plotting all requested track
%     overlays on the slice set from `track_nums(1)`.
%   - Requires `sv_weight_plot`. If `freezeColors` exists on the MATLAB
%     path, it will be called for backward compatibility.
%
% Example
%   sag_sliceplot_rb(mr_slices, -5:5:10, zeros(4,1), 'y', [], 1)

    %% ---- Input handling ----
    if nargin < 2 || isempty(measure_depths)
        error('measure_depths must be provided.');
    end

    if nargin < 3 || isempty(plot_wts)
        error('plot_wts must be provided.');
    end

    if nargin < 4 || isempty(im_zoom)
        im_zoom = false;
    end

    if nargin < 5
        mr_clims = [];
    end

    if nargin < 6 || isempty(track_nums)
        track_nums = 1;
    end

    % Validate mr_slices
    requiredFields = {'sag_slices','y','z','dbs_ang_sag','z_offset','y_offset','y_trackoffset'};
    missing = requiredFields(~isfield(mr_slices, requiredFields));
    if ~isempty(missing)
        error('mr_slices is missing required field(s): %s', strjoin(missing, ', '));
    end

    % Normalize track numbers
    track_nums = track_nums(:).';
    if ~isnumeric(track_nums) || any(track_nums < 1) || any(mod(track_nums,1) ~= 0)
        error('track_nums must be a vector of positive integer indices.');
    end

    % Normalize zoom input
    if islogical(im_zoom)
        doZoom = im_zoom;
    elseif ischar(im_zoom) || (isstring(im_zoom) && isscalar(im_zoom))
        im_zoom = lower(string(im_zoom));
        if any(im_zoom == ["y","yes","true","1"])
            doZoom = true;
        elseif any(im_zoom == ["n","no","false","0"])
            doZoom = false;
        else
            error('im_zoom must be logical or one of: ''y'', ''n''.');
        end
    else
        error('im_zoom must be logical or a scalar char/string.');
    end

    measure_depths = measure_depths(:);

    % Slices are taken from the first requested track (legacy behavior)
    if size(mr_slices.sag_slices,2) < track_nums(1)
        error('track_nums(1) exceeds available sagittal slice columns.');
    end
    slices = mr_slices.sag_slices(:, track_nums(1));

    y = mr_slices.y(:);
    z = mr_slices.z(:);

    % dbs_ang_sag may be scalar or vector
    if isscalar(mr_slices.dbs_ang_sag)
        dbs_ang_sag = mr_slices.dbs_ang_sag;
    else
        if numel(mr_slices.dbs_ang_sag) < track_nums(1)
            error('mr_slices.dbs_ang_sag does not contain the requested track index.');
        end
        dbs_ang_sag = mr_slices.dbs_ang_sag(track_nums(1));
    end

    implant_depth = mr_slices.z_offset;
    y_offset = mr_slices.y_offset;

    y_trackoffset = mr_slices.y_trackoffset;
    if isscalar(y_trackoffset)
        % allow scalar offsets
        y_trackoffset = repmat(y_trackoffset, 1, max(track_nums));
    else
        y_trackoffset = y_trackoffset(:).';
    end
    if numel(y_trackoffset) < max(track_nums)
        error('mr_slices.y_trackoffset does not contain all requested track indices.');
    end

    % Normalize plot_wts size
    nDepth = numel(measure_depths);
    nTrack = numel(track_nums);

    if isvector(plot_wts) && nTrack == 1
        plot_wts = plot_wts(:);
    end

    if ~ismatrix(plot_wts) || size(plot_wts,1) ~= nDepth || size(plot_wts,2) ~= nTrack
        error('plot_wts must have size [%d x %d].', nDepth, nTrack);
    end

    %% ---- Scale to maximum weight ----
    wm = max(abs(plot_wts(:)));
    if isempty(wm) || isnan(wm) || wm == 0
        wm = 1;
    end

    %% ---- Compute target point and measurement locations ----
    y0_center = -sin(dbs_ang_sag) * implant_depth - y_offset;
    z0_center = -cos(dbs_ang_sag) * implant_depth;

    yR = sin(dbs_ang_sag) * measure_depths + y0_center;
    zR = cos(dbs_ang_sag) * measure_depths + z0_center;

    %% ---- Zooming ----
    if doZoom
        zR_spanhalf = 3 * (max(zR) - min(zR));
        if zR_spanhalf == 0
            zR_spanhalf = 5;
        end
        z_inds = find(z > (min(zR) - zR_spanhalf) & z < (max(zR) + zR_spanhalf));
        y_inds = find(y > (mean(yR) - 2*zR_spanhalf) & y < (mean(yR) + 2*zR_spanhalf));
    else
        z_inds = 1:numel(z);
        y_inds = 1:numel(y);
    end

    if isempty(z_inds), z_inds = 1:numel(z); end
    if isempty(y_inds), y_inds = 1:numel(y); end

    %% ---- Create tiled layout ----
    nSlices = numel(slices);
    nCols = ceil(sqrt(nSlices));
    nRows = ceil(nSlices / nCols);

    hFig = figure;
    tl = tiledlayout(hFig, nRows, nCols, 'TileSpacing', 'compact', 'Padding', 'compact');

    hAx = gobjects(nSlices,1);

    %% ---- Plot each slice ----
    for iSlice = 1:nSlices
        hAx(iSlice) = nexttile(tl);

        currSlice = slices(iSlice).im_slice;

        surf(hAx(iSlice), ...
            y(y_inds), z(z_inds), currSlice(y_inds, z_inds).', ...
            'EdgeColor', 'none');
        view(hAx(iSlice), 0, 90);
        colormap(gray);

        % Apply MRI-specific contrast limits if provided
        if ~isempty(mr_clims)
            matchIdx = find(strcmpi({mr_clims.name}, slices(iSlice).label), 1);
            if ~isempty(matchIdx)
                set(hAx(iSlice), 'CLim', mr_clims(matchIdx).clims);
            end
        end

        if exist('freezeColors','file') == 2
            freezeColors;
        end

        axis(hAx(iSlice), 'equal');
        axis(hAx(iSlice), 'tight');
        axis(hAx(iSlice), 'off');

        hold(hAx(iSlice), 'on');

        % Weight overlays
        for iTrack = 1:nTrack
            sv_weight_plot( ...
                yR + y_trackoffset(track_nums(iTrack)), ...
                zR, ...
                plot_wts(:, iTrack), ...
                wm);
        end

        hold(hAx(iSlice), 'off');

        % Title
        lbl = strrep(slices(iSlice).label, '_', ' ');
        trk = strtrim(num2str(track_nums));
        title(hAx(iSlice), sprintf('%s, track(s) %s, r^2_{max}=%d', lbl, trk, wm));
    end

    linkaxes(hAx, 'xy');
end


        