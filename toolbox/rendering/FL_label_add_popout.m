function FL_label_add_popout(locs, bad_channels, plot_offset, th, phi, msize, dispLegend)
% FL_LABEL_ADD_POPOUT Plot electrode positions with an angled popout offset.
%
% Syntax
%   FL_label_add_popout(locs)
%   FL_label_add_popout(locs, bad_channels)
%   FL_label_add_popout(locs, bad_channels, plot_offset)
%   FL_label_add_popout(locs, bad_channels, plot_offset, th, phi)
%   FL_label_add_popout(locs, bad_channels, plot_offset, th, phi, msize)
%   FL_label_add_popout(locs, bad_channels, plot_offset, th, phi, msize, dispLegend)
%
% Inputs
%   locs          - N-by-3 electrode coordinates [X Y Z].
%   bad_channels  - Indices of bad channels. Default: [].
%   plot_offset   - Relative magnitude of the electrode popout.
%                   Default: 0.05.
%   th            - Azimuth of the offset direction in degrees.
%                   Default: 90.
%   phi           - Elevation of the offset direction in degrees.
%                   Default: 90.
%   msize         - Electrode marker size. Default: 18.
%   dispLegend    - Display good/bad channel legend. Default: false.
%
% The offset direction follows the legacy convention:
%
%   [cosd(th-90)*cosd(phi), ...
%    sind(th-90)*cosd(phi), ...
%    sind(phi)]
%
% Author
%   Created by KJM, 2023
%   Modified by Frederik Lampert

%% ---- Input handling ----
if nargin < 2 || isempty(bad_channels)
    bad_channels = [];
end

if nargin < 3 || isempty(plot_offset)
    plot_offset = 0.05;
end

if nargin < 4 || isempty(th)
    th = 90;
end

if nargin < 5 || isempty(phi)
    phi = 90;
end

if nargin < 6 || isempty(msize)
    msize = 18;
end

if nargin < 7 || isempty(dispLegend)
    dispLegend = false;
end

if ~isnumeric(locs) || size(locs,2) ~= 3
    error('locs must be an Nx3 numeric matrix.');
end

if ~isnumeric(bad_channels)
    error('bad_channels must be a numeric vector of indices.');
end

bad_channels = bad_channels(:).';
bad_channels = bad_channels(bad_channels >= 1 & bad_channels <= size(locs,1));
bad_channels = unique(round(bad_channels));

%% ---- Compute simple Z-direction offset ----
% plot_offset : relative magnitude of the offset
% th          : azimuth angle in degrees
% phi         : elevation angle in degrees

% The direction vector follows the same convention as the legacy code:
%   th  -> rotation in the XY plane
%   phi -> elevation from the XY plane
% Scale offset relative to the overall spatial extent of the electrode cloud

cloudExtent = max(range(locs, 1));

if cloudExtent == 0
    cloudExtent = 1;
end

scale = plot_offset * cloudExtent;
% Unit vector defining the offset direction
offsetDir = [ ...
    cosd(th - 90) * cosd(phi), ...
    sind(th - 90) * cosd(phi), ...
    sind(phi)];
% Apply identical offset to every electrode
a_offset = scale * offsetDir;

% Apply offset
locs = locs + a_offset;

%% ---- Identify good channels ----
good_chnls = 1:size(locs,1);
good_chnls(bad_channels) = [];

%% ---- Plot good channels ----
g_plts = plot3(locs(good_chnls,1), locs(good_chnls,2), locs(good_chnls,3), 'o', ...
    'MarkerSize', msize, ...
    'LineWidth', 0.5, ...
    'MarkerEdgeColor', 0.4*[1 1 1], ...
    'MarkerFaceColor', 0.99*[ 1 1  1]);
hold on

%% ---- Plot bad channels ----
if ~isempty(bad_channels)
    b_plts = plot3(locs(bad_channels,1), locs(bad_channels,2), locs(bad_channels,3), 'o', ...
        'MarkerSize', msize, ...
        'LineWidth', 0.5, ...
        'MarkerEdgeColor', 0.4*[1 1 1], ...
        'MarkerFaceColor', [1 0 0]);
else
    b_plts = gobjects(0);
end

%% ---- Add legend ----
if dispLegend
    if ~isempty(bad_channels)
        legend([g_plts, b_plts], {'Good channels', 'Bad channels'}, 'Location', 'best');
    else
        legend(g_plts, {'Good channels'}, 'Location', 'best');
    end
end

%% ---- Label each electrode ----
for k = 1:size(locs,1)
    text(locs(k,1)*1.01, locs(k,2)*1.01, locs(k,3)*1.01, num2str(k), ...
        'FontSize', 10, ...
        'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'middle');
end

%% ---- Plot formatting ----
xlabel('X-axis');
ylabel('Y-axis');
zlabel('Z-axis');
title('Electrode Positions');
axis equal
hold off

end