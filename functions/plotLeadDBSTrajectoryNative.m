function h = plotLeadDBSTrajectoryNative(reconFile, ax, varargin)
% plotLeadDBSTrajectoryNative Plot Lead-DBS electrode trajectory in native space.
%
% Inputs
%   reconFile : path to Lead-DBS reconstruction .mat file
%   ax        : optional target axes handle
%
% Name-value options
%   'ShaftColor'   : RGB or color char, default [0.2 0.2 0.2]
%   'ContactColor' : RGB or color char, default [0.8 0 0]
%   'LineWidth'    : shaft line width, default 3
%   'MarkerSize'   : contact marker size, default 50
%   'ShowLabels'   : logical, default false
%
% Output
%   h : struct of plot handles

    if nargin < 1 || isempty(reconFile)
        [f,p] = uigetfile({'*.mat','MAT files (*.mat)'}, ...
            'Select Lead-DBS reconstruction file');
        if isequal(f,0)
            error('No reconstruction file selected.');
        end
        reconFile = fullfile(p,f);
    end

    if nargin < 2 || isempty(ax)
        figure;
        ax = axes;
    end

    p = inputParser;
    addParameter(p, 'ShaftColor', [0.2 0.2 0.2]);
    addParameter(p, 'ContactColor', [0.8 0 0]);
    addParameter(p, 'LineWidth', 3);
    addParameter(p, 'MarkerSize', 50);
    addParameter(p, 'ShowLabels', false);
    parse(p, varargin{:});

    shaftColor   = p.Results.ShaftColor;
    contactColor = p.Results.ContactColor;
    lineWidth    = p.Results.LineWidth;
    markerSize   = p.Results.MarkerSize;
    showLabels   = p.Results.ShowLabels;

    S = load(reconFile);

    if ~isfield(S, 'reco')
        error('Reconstruction file does not contain variable "reco".');
    end

    reco = S.reco;

    if ~isfield(reco, 'native')
        error('reco.native not found in reconstruction file.');
    end

    if ~isfield(reco.native, 'trajectory') || isempty(reco.native.trajectory)
        error('reco.native.trajectory not found or empty.');
    end

    if ~isfield(reco.native, 'coords_mm') || isempty(reco.native.coords_mm)
        error('reco.native.coords_mm not found or empty.');
    end

    traj = reco.native.trajectory{1,1};
    coords = reco.native.coords_mm{1,1};;

    if size(traj,2) ~= 3
        error('reco.native.trajectory must be Nx3.');
    end

    if size(coords,2) ~= 3
        error('reco.native.coords_mm must be Nx3.');
    end

    hold(ax, 'on');

    % shaft / centerline
    h.shaft = plot3(ax, ...
        traj(:,1), traj(:,2), traj(:,3), ...
        '-', 'Color', shaftColor, 'LineWidth', lineWidth);

    % contacts
    h.contacts = scatter3(ax, ...
        coords(:,1), coords(:,2), coords(:,3), ...
        markerSize, contactColor, 'filled');

    % optional labels
    h.labels = gobjects(0);
    if showLabels
        nC = size(coords,1);
        h.labels = gobjects(nC,1);
        for i = 1:nC
            h.labels(i) = text(ax, ...
                coords(i,1), coords(i,2), coords(i,3), ...
                sprintf(' %d', i), ...
                'Color', contactColor, 'FontSize', 10, ...
                'HorizontalAlignment', 'left', ...
                'VerticalAlignment', 'middle');
        end
    end

    axis(ax, 'equal');
    view(ax, 3);
    grid(ax, 'on');

    xlabel(ax, 'X (mm)');
    ylabel(ax, 'Y (mm)');
    zlabel(ax, 'Z (mm)');

    hold(ax, 'off');
end