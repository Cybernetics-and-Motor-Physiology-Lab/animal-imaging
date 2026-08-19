function inplane_plot = dbs_inplane_sliceplot_sites(aggregateInput, mriSpec, depths, plane)
% dbs_inplane_sliceplot_sites  Plot DBS in-plane slices from an aggregate file/struct.
%
% Inputs
%   aggregateInput : either
%       - path to an aggregate .mat file containing variable "aggregates"
%       - aggregate struct directly
%
%   mriSpec : MRI selection, optional
%       - []           -> UI selection from available MRI fields
%       - numeric      -> index into MRI field list
%       - char/string  -> MRI field name
%
%   depths : numeric vector
%       Electrode/contact depths relative to the DBS tip.
%
%   plane : optional
%       'both' (default), 'coronal', 'cor', 'sagittal', 'sagital', 'sag'
%
% Output
%   inplane_plot : struct with fields
%       .axes.coronal
%       .axes.sagittal
%       .coords.x0
%       .coords.y0
%       .coords.z0
%       .angles.dbs_ang_cor
%       .angles.dbs_ang_sag
%       .mri_field
%       .aggregate

    %% ---- Validate aggregate input ----
    if nargin < 1 || isempty(aggregateInput)
        [f,p] = uigetfile({'*.mat','MAT files (*.mat)'}, 'Select aggregate file');
        if isequal(f,0)
            error('No aggregate input provided.');
        end
        aggregateInput = fullfile(p,f);
    end

    if isstruct(aggregateInput)
        if isfield(aggregateInput, 'aggregates')
            aggregates = aggregateInput.aggregates;
        else
            aggregates = aggregateInput;
        end
    else
        aggregatePath = string(aggregateInput);
        if ~isfile(aggregatePath)
            error('Aggregate file not found: %s', aggregatePath);
        end

        S = load(aggregatePath);
        if isfield(S, 'aggregates')
            aggregates = S.aggregates;
        else
            error('Aggregate file must contain variable "aggregates".');
        end
    end

    %% ---- Validate aggregate contents ----
    if ~isfield(aggregates, 'data_dbs')
        error('Aggregate structure must contain field "data_dbs".');
    end
    if ~isfield(aggregates.data_dbs, 'brain_info') || ~isfield(aggregates.data_dbs.brain_info, 'mat')
        error('aggregates.data_dbs.brain_info.mat is required.');
    end
    if ~isfield(aggregates.data_dbs, 'dbs')
        error('aggregates.data_dbs.dbs is required.');
    end

    %% ---- Available MRI fields ----
    allFields = fieldnames(aggregates);
    mriFields = allFields(~strcmp(allFields, 'data_dbs'));

    if isempty(mriFields)
        error('No MRI fields found in aggregate structure.');
    end

    %% ---- MRI selection ----
    if nargin < 2 || isempty(mriSpec)
        [idx, ok] = listdlg( ...
            'PromptString', 'Select MRI to plot', ...
            'SelectionMode', 'single', ...
            'ListString', mriFields);

        if ~ok
            error('No MRI field selected.');
        end
        mriField = string(mriFields{idx});

    elseif isnumeric(mriSpec) && isscalar(mriSpec)
        if mriSpec < 1 || mriSpec > numel(mriFields)
            error('mriSpec index out of range. Valid range: 1..%d', numel(mriFields));
        end
        mriField = string(mriFields{mriSpec});

    elseif ischar(mriSpec) || (isstring(mriSpec) && isscalar(mriSpec))
        mriField = string(mriSpec);
        if ~ismember(mriField, string(mriFields))
            error('Requested MRI field "%s" not found in aggregate structure.', mriField);
        end

    else
        error('mriSpec must be empty, a numeric index, or a field name.');
    end

    %% ---- Depths ----
    if nargin < 3 || isempty(depths)
        error('depths must be provided.');
    end
    depths = depths(:);

    %% ---- Plane ----
    if nargin < 4 || isempty(plane)
        plane = "both";
    end
    plane = lower(string(plane));

    validPlanes = ["both","coronal","cor","sagittal","sagital","sag"];
    if ~any(plane == validPlanes)
        error('plane must be one of: both, coronal, cor, sagittal, sagital, sag');
    end

    %% ---- Get selected MRI ----
    bmat = aggregates.data_dbs.brain_info.mat;
    bvol = aggregates.(mriField);

    if ndims(bvol) ~= 3
        error('Selected MRI field "%s" is not a 3D volume.', mriField);
    end

    %% ---- Coordinate vectors ----
    x = (1:size(bvol,1)).' * bmat(1,1) + bmat(1,4);
    y = (1:size(bvol,2)).' * bmat(2,2) + bmat(2,4);
    z = (1:size(bvol,3)).' * bmat(3,3) + bmat(3,4);

    %% ---- DBS lead geometry ----
    dbs = vox2pos(aggregates.data_dbs.brain_info.mat, aggregates.data_dbs.dbs);

    [pc_vecs, ~, ~] = pca(dbs);
    dbsAxis = pc_vecs(:,1);

    dbs_ang_cor = atan(dbsAxis(1) / dbsAxis(3));
    dbs_ang_sag = atan(dbsAxis(2) / dbsAxis(3));

    %% ---- Initialize output ----
    inplane_plot = struct();
    inplane_plot.axes = struct('coronal', [], 'sagittal', []);
    inplane_plot.coords = struct('x0', struct(), 'y0', struct(), 'z0', struct());
    inplane_plot.angles = struct('dbs_ang_cor', dbs_ang_cor, 'dbs_ang_sag', dbs_ang_sag);
    inplane_plot.mri_field = char(mriField);
    inplane_plot.aggregate = aggregates;

    %% ---- Coronal plot ----
    if any(plane == ["both","coronal","cor"])
        figure('Name', ['DBS In-plane Coronal: ' char(mriField)]);

        % keeping your current hardcoded slice choice
        curr_image = squeeze(bvol(:, floor(abs(bmat(2,4))), :));

        inplane_plot.axes.coronal = axes('Position', [.05 .05 .9 .9]);
        imagesc(x, z, curr_image.');
        axis equal
        axis tight
        axis off
        set(gca, 'YDir', 'normal')
        colormap(gray)
        hold on

        depth_line = linspace(min(depths)-1, max(depths)+1, 100).';
        x_line = sin(dbs_ang_cor) * depth_line + dbs(1,1);
        z_line = cos(dbs_ang_cor) * depth_line + dbs(1,3);
        plot(x_line, z_line, 'w:', 'LineWidth', 1.5)

        x0_cor = sin(dbs_ang_cor) * depths + dbs(1,1);
        z0_cor = cos(dbs_ang_cor) * depths + dbs(1,3);
        y0_cor = nan(size(depths));

        plot(x0_cor, z0_cor, 'r*', 'MarkerSize', 5, 'LineWidth', 1)

        hold off

        inplane_plot.coords.x0.coronal = x0_cor;
        inplane_plot.coords.y0.coronal = y0_cor;
        inplane_plot.coords.z0.coronal = z0_cor;
    end

    %% ---- Sagittal plot ----
    if any(plane == ["both","sagittal","sagital","sag"])
        figure('Name', ['DBS In-plane Sagittal: ' char(mriField)]);

        % keeping your current hardcoded slice choice
        curr_image = squeeze(bvol(floor(abs(bmat(1,4))), :, :));

        inplane_plot.axes.sagittal = axes('Position', [.05 .05 .9 .9]);
        imagesc(y, z, curr_image.');
        axis equal
        axis tight
        axis off
        set(gca, 'YDir', 'normal')
        colormap(gray)
        hold on

        depth_line = linspace(min(depths)-1, max(depths)+1, 100).';
        y_line = sin(dbs_ang_sag) * depth_line + dbs(1,2);
        z_line = cos(dbs_ang_sag) * depth_line + dbs(1,3);
        plot(y_line, z_line, 'w:', 'LineWidth', 1.5)

        y0_sag = sin(dbs_ang_sag) * depths + dbs(1,2);
        z0_sag = cos(dbs_ang_sag) * depths + dbs(1,3);
        x0_sag = nan(size(depths));

        plot(y0_sag, z0_sag, 'r*', 'MarkerSize', 5, 'LineWidth', 1)

        hold off

        inplane_plot.coords.x0.sagittal = x0_sag;
        inplane_plot.coords.y0.sagittal = y0_sag;
        inplane_plot.coords.z0.sagittal = z0_sag;
    end
end