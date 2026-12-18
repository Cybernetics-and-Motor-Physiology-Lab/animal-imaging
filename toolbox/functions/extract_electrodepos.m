function [centers, labels] = extract_electrodepos(filepaths)
% EXTRACT_ELECTRODEPOS Extracts electrode positions from a grid-specific NIfTI segment file.
%
% This script processes NIfTI files that contain segmented electrode positions, determines
% their center coordinates in native space, and stores the results in a tab-separated format.
% ###############################################################################################
% Using Slicer3D, the post-op CT (coregistered to the pre-op T1) was visually inspected and the electrodes on each of the each grids, the
% ground pole, the lead wires, the fixation bridges and screws were identified and marked as seperate segments in the volume data. The
% resulting segments were exported (1) to segment nifti file (/derivates/implanted_segments/can02/all_segments.nii) that holds all elements, 
% and (2) to seperate segment nifti files, where each file contains specific elements (such as only one grid). This script reads a grid
% segment nifti file and determines, based on the header information, the center of each electrode in native space. The result is stored
% as a tab seperated file so it can be reordered and combined to produce the BIDS compliant _electrodes.tsv file.
%
% Note: this only gives the positions of the electrodes. The naming/order of the electrodes might not match the
%       layout on the brain, take care to reorganize the entries in the electrodes.tsv to match channel number/name to
%       the position on the implanted leaf using the technical drawings and implant placement information.
% ###############################################################################################
%
% ## Overview:
% - The script reads a grid segment NIfTI file.
% - It extracts electrode positions using volume segmentation.
% - It computes the center of each electrode.
% - It generates corresponding electrode labels.
%
% ## Input:
% - filepaths: A string or cell array of strings representing the file paths to NIfTI segment files.
%
% ## Output:
% - centers: An Nx3 matrix containing the XYZ coordinates of electrode centers.
% - labels: A cell array of strings with labels for each electrode (e.g., 'E1', 'E2', ...).
%
% ## Prerequisites:
% - Requires a function `readVol` to read NIfTI files.
% - Requires `bwlabeln` from the Image Processing Toolbox.
%
% ## Notes:
% - The electrode positions extracted may not correspond to the order in which they were implanted.
% - Ensure correct electrode labeling and alignment with the implant placement documentation.
%
% ## Original Authors:
% - Created by Max Van Den Boom.
% - Modified and adjusted by Frederik Lampert, 2025.

% Ensure input is a cell array, convert if necessary
if ~iscell(filepaths)
    filepaths = {filepaths};
end

% Initialize output variables
centers = [];

% Loop through each provided grid file
for grd = 1:length(filepaths)
    % Get the current file path
    inputFile = filepaths{grd};

    % Load the segmented grid volume
    [data, ~, pos] = readVol(inputFile);

    % Identify individual electrode positions using connected component labeling
    % 'bwlabeln' segments connected voxels; connectivity parameter defines adjacency criteria
    [L, n] = bwlabeln(data, 6); % <--------- May need to adjust connectivity (6, 18 or 26)
    
    % Initialize matrix to store electrode centers
    grid_centers = nan(n, 3);
    
    % Compute the center of each labeled electrode
    for iElec = 1:n
        % Extract voxel positions belonging to the current electrode
        voxs = pos(:, L(:) == iElec)';
        % Compute mean position to determine the electrode center
        grid_centers(iElec, :) = mean(voxs, 1);
    end
    
    % Append the extracted centers to the output matrix
    centers = [centers; grid_centers];
end


% Generate labels for electrodes (E1, E2, ...)
labels = cell(size(centers,1),1);
for ii = 1:size(centers,1)
    labels{ii} = ['E', num2str(ii)];
end

end
