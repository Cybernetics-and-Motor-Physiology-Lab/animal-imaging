function br_obj = canine_segment(lbl_num, file_path)
%--------------------------------------------------------------------------
% Function: canine_segment
%--------------------------------------------------------------------------
% Description:
%   This function generates a surface object from a selected NIfTI volume
%   based on a specified label number. It processes the image to isolate
%   the desired label, applies smoothing, and computes the isosurface for
%   3D visualization or further analysis.
%
% Usage:
%   br_obj = canine_segment(lbl_num)
%
% Input:
%   lbl_num (integer)
%       The label number corresponding to the region of interest in the
%       NIfTI volume that you want to segment.
%   file_path (char) - optional
%       optional variable to specify path to nifti file
%
% Output:
%   br_obj (struct)
%       A structure containing the vertices and faces of the segmented
%       surface:
%           - br_obj.vert: N-by-3 matrix of vertex coordinates.
%           - br_obj.tri: M-by-3 matrix of indices defining triangular faces.
%
% Dependencies:
%   - SPM (Statistical Parametric Mapping) toolbox for MATLAB.
%   - sm_filt function for smoothing the volume data.
%
% Example:
%   % Segment the region with label number 5
%   segmented_obj = canine_segment(5);
%
% Author:
%   KJM, August 2024
% Modified and documented using ChatGPT
%--------------------------------------------------------------------------

%% Parameters Initialization
sm_par = 1;          % Smoothing parameter to control the degree of smoothing
isoparm = 0.65;      % Threshold for identifying the surface contour

%% Load Gray Matter Image

if nargin > 1 && ~isempty(file_path) 
    % Specify filepath for spm
    data.gName = [file_path,',1'];
else
    % Prompt the user to select a gray matter NIfTI image
    [data.gName] = spm_select(1, 'image', 'Select image with gray matter');
end

brain_info = spm_vol(data.gName);      % Get volume information
[a] = spm_read_vols(brain_info);       % Read the volume data

%% Isolate the Desired Label
% Zero out all voxels that do not match the specified label number
a(a ~= lbl_num) = 0;

%% Apply Smoothing
% Smooth the binary volume to create a more continuous surface
a = sm_filt(a, sm_par);

%% Scaling Factors for Tessellation
% Calculate scaling factors based on the affine transformation matrix
xst = sqrt(sum(brain_info.mat(:,2).^2));  % Scaling for X-axis
yst = sqrt(sum(brain_info.mat(:,1).^2));  % Scaling for Y-axis
zst = sqrt(sum(brain_info.mat(:,3).^2));  % Scaling for Z-axis

%% Generate Isosurface
% Create a mesh representation of the surface at the specified threshold
fv = isosurface(...
    (1:size(a,2)) * xst, ...           % X-coordinates scaled
    (1:size(a,1)) * yst, ...           % Y-coordinates scaled
    (1:size(a,3)) * zst, ...           % Z-coordinates scaled
    a, ...                               % Volume data
    isoparm ...                          % Isovalue for the surface
    );
vert = fv.vertices;  % Extract vertex coordinates
tri = fv.faces;      % Extract face indices

%% Reorder and Transform Vertices
% Adjust vertex coordinates to match the original volume's space
vert(:,1) = vert(:,1) / xst;  % Normalize X
vert(:,2) = vert(:,2) / yst;  % Normalize Y
vert(:,3) = vert(:,3) / zst;  % Normalize Z

% Swap X and Y axes
cx = vert(:,1);
cy = vert(:,2);
vert(:,1) = cy;
vert(:,2) = cx;
clear cx cy

% Apply the affine transformation to align with the volume's space
vert = vert * brain_info.mat(1:3,1:3)' + ...
    repmat(brain_info.mat(1:3,4)', size(vert,1), 1);

%% Create Output Structure
% Store the vertices and faces in the output structure
br_obj.vert = vert;  % Vertex coordinates
    br_obj.tri = tri;    % Triangle face indices

end