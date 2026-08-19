function build_seeg_lead(coords_matrix, lead_name, color_scheme, ax)
% BUILD_SEEG_LEAD - Renders sEEG/DBS lead from coordinate matrix
%
% IMPORTANT: This function adds to the CURRENT axes without managing hold state.
% The calling script should use 'hold on' before calling this function.
%
% Usage:
%   % Setup figure and set hold ONCE
%   figure; hold on;
%   insula = tripatch(whole_insula, 'nofigure', [0.89, 0.78, 0.69]);
%   shading interp; lighting gouraud; material dull;
%   
%   % Plot multiple electrodes (hold persists)
%   coords1 = [x1, y1, z1; x2, y2, z2; ...; xn, yn, zn];
%   build_seeg_lead(coords1, 'LV', 'high_contrast')
%   build_seeg_lead(coords2, 'LJ', 'high_contrast')
%   build_seeg_lead(coords3, 'LP', 'platinum')
%   hold off;  % Turn off when done
%
% Inputs:
%   coords_matrix - n x 3 matrix of electrode coordinates [x, y, z]
%                   Rows ordered from tip (first) to top (last)
%                   NaN rows (contacts outside brain) are automatically removed
%   lead_name     - Lead name for labeling (e.g., 'RP', 'RA', 'RB')
%   color_scheme  - 'high_contrast' or 'platinum' (default: 'high_contrast')
%   ax            - (optional) axis handle to plot on (default: gca)
%
% Inspired by Lead-DBS electrode rendering (ea_showelectrode.m)

%% Handle optional arguments
if nargin < 4
    ax = gca;  % Use current axes if not specified
end
if nargin < 3
    color_scheme = 'high_contrast';
end

%% Validate and parse coordinates
if size(coords_matrix, 2) ~= 3
    error('coords_matrix must be n x 3 (each row: x, y, z)');
end

%% Remove NaN rows (contacts outside brain)
nan_rows = any(isnan(coords_matrix), 2);
n_nan = sum(nan_rows);

if n_nan > 0
    nan_indices = find(nan_rows);
    fprintf('Lead %s: Removing %d contact(s) with NaN coordinates (outside brain): ', ...
        lead_name, n_nan);
    fprintf('%d ', nan_indices);
    fprintf('\n');
    
    coords_matrix = coords_matrix(~nan_rows, :);
end

coords = coords_matrix;
n_contacts = size(coords, 1);

if n_contacts < 2
    warning('Lead %s: Only %d valid contact(s) after removing NaN. Need at least 2 to render electrode. Skipping.', ...
        lead_name, n_contacts);
    return;
end

% Auto-generate contact names (accounting for removed contacts)
contact_names = cell(n_contacts, 1);
valid_indices = find(~nan_rows);
for i = 1:n_contacts
    contact_names{i} = sprintf('%s%d', lead_name, valid_indices(i));
end

fprintf('Plotting lead %s with %d valid contacts\n', lead_name, n_contacts);

%% Electrode specs (typical sEEG)
lead_diameter = .635;    % mm
contact_length = 1.5;    % mm
contact_spacing = 0.5;   % mm (inter-electrode)
npts = 24;               % mesh resolution

%% Define color scheme
% Convert to lowercase for case-insensitive matching
color_scheme = lower(color_scheme);

switch color_scheme
    case {'high_contrast', 'highcontrast', 'high'}
        lead_color = [0.85, 0.85, 0.85];      % Light grey shaft
        contact_color = [0.10, 0.10, 0.10];   % Very dark contacts
        tip_color = [0.50, 0.50, 0.50];       % Medium grey tip
        scheme_name = 'High Contrast';
        
    case {'platinum', 'plat'}
        lead_color = [0.70, 0.72, 0.75];      % Light metallic shaft
        contact_color = [0.50, 0.52, 0.56];   % Medium metallic contacts
        tip_color = [0.60, 0.62, 0.65];       % Medium-light tip
        scheme_name = 'Platinum';
        
    otherwise
        warning('Unknown color scheme "%s". Using high_contrast.', color_scheme);
        lead_color = [0.85, 0.85, 0.85];
        contact_color = [0.10, 0.10, 0.10];
        tip_color = [0.50, 0.50, 0.50];
        scheme_name = 'High Contrast';
end

fprintf('Using color scheme: %s\n', scheme_name);

%% NOTE: Assumes 'hold on' is already set by calling script
% We do NOT call hold(ax, 'on') here to avoid interfering with hold state

%% Calculate lead axis direction
lead_axis = coords(end,:) - coords(1,:);
lead_axis = lead_axis / norm(lead_axis);

lead_radius = lead_diameter / 2;

%% Draw contacts and insulation
for i = 1:n_contacts
    coord = coords(i,:);
    
    % Contact cylinder (centered on coord)
    contact_start = coord - lead_axis * (contact_length / 2);
    contact_end = coord + lead_axis * (contact_length / 2);
    
    draw_cylinder_between(ax, contact_start, contact_end, lead_radius, ...
        contact_color, 1.0, npts);
    
    % Insulation to next contact
    if i < n_contacts
        next_coord = coords(i+1,:);
        next_contact_start = next_coord - lead_axis * (contact_length / 2);
        
        draw_cylinder_between(ax, contact_end, next_contact_start, lead_radius, ...
            lead_color, 0.5, npts);
    end
end

%% Draw tip
tip_base = coords(1,:) - lead_axis * (contact_length / 2);
tip_end = tip_base - lead_axis * lead_diameter * 1.2;

draw_cylinder_between(ax, tip_base, tip_end, lead_radius, tip_color, 0.7, npts);
draw_sphere(ax, tip_end, lead_radius, tip_color, 0.7, npts);

%% Draw lead extension above top contact
lead_extension = 15.0;  % mm
top_end = coords(end,:) + lead_axis * (contact_length / 2);
lead_top = top_end + lead_axis * lead_extension;

draw_cylinder_between(ax, top_end, lead_top, lead_radius, lead_color, 0.5, npts);

fprintf('Done! Lead %s plotted with %d contacts.\n', lead_name, n_contacts);

end

%% Helper: Draw cylinder between two points
function draw_cylinder_between(ax, p1, p2, radius, color, alpha, npts)
    v = p2 - p1;
    len = norm(v);
    if len == 0, return; end
    v = v / len;
    
    % Find perpendicular vectors
    if abs(v(1)) < 0.9
        n1 = cross(v, [1,0,0]);
    else
        n1 = cross(v, [0,1,0]);
    end
    n1 = n1 / norm(n1);
    n2 = cross(v, n1);
    
    % Generate mesh
    theta = linspace(0, 2*pi, npts);
    t = [0, 1];
    [Theta, T] = meshgrid(theta, t);
    
    X = p1(1) + v(1)*len*T + radius*(n1(1)*cos(Theta) + n2(1)*sin(Theta));
    Y = p1(2) + v(2)*len*T + radius*(n1(2)*cos(Theta) + n2(2)*sin(Theta));
    Z = p1(3) + v(3)*len*T + radius*(n1(3)*cos(Theta) + n2(3)*sin(Theta));
    
    surf(ax, X, Y, Z, 'FaceColor', color, 'EdgeColor', 'none', ...
        'FaceAlpha', alpha, 'FaceLighting', 'gouraud');
end

%% Helper: Draw sphere
function draw_sphere(ax, center, radius, color, alpha, npts)
    [X, Y, Z] = sphere(npts);
    X = center(1) + radius * X;
    Y = center(2) + radius * Y;
    Z = center(3) + radius * Z;
    
    surf(ax, X, Y, Z, 'FaceColor', color, 'EdgeColor', 'none', ...
        'FaceAlpha', alpha, 'FaceLighting', 'gouraud');
end