clear; close all; clc

%% Add paths
addpath('/Users/lampert.frederik/Documents/MATLAB/inpolyhedron-3');

%% Load brain mesh and reference NIfTI
load('/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/kjm_processing_pipeline/belka_brain.mat');

src_file = ['/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/data/sub-c01/imaging/skullStripped_sub-c01_ses-preop_acq-corMPRAGE_T1w.nii'];

info = niftiinfo(src_file);
volSize = info.ImageSize(1:3);
T = info.Transform.T;

%% Extract mesh
% cortex.vert contains vertices in NIfTI/world coordinates.
% cortex.tri contains the triangular faces.
verticesWorld = double(cortex.vert);
faces = double(cortex.tri);

%% Convert mesh vertices from world coordinates back to voxel coordinates
% niftiinfo uses the row-vector convention:
%   [x y z 1] = [i j k 1] * T
% Therefore:
%   [i j k 1] = [x y z 1] / T
verticesVoxelH = [verticesWorld, ones(size(verticesWorld,1),1)] / T;
verticesVoxel = verticesVoxelH(:,1:3);

% Check that the reconstructed mesh lies within the reference volume.
fprintf('Reference volume size: [%d %d %d]\n', volSize);
fprintf('Mesh voxel-coordinate range:\n');
fprintf('  Dim 1: %.2f to %.2f\n', min(verticesVoxel(:,1)), max(verticesVoxel(:,1)));
fprintf('  Dim 2: %.2f to %.2f\n', min(verticesVoxel(:,2)), max(verticesVoxel(:,2)));
fprintf('  Dim 3: %.2f to %.2f\n', min(verticesVoxel(:,3)), max(verticesVoxel(:,3)));

%% Restrict voxelization to mesh bounding box
% Add a small margin to ensure boundary voxels are included.
margin = 1;

bboxMin = max(floor(min(verticesVoxel,[],1)) - margin, [1 1 1]);
bboxMax = min(ceil(max(verticesVoxel,[],1)) + margin, volSize);

if any(bboxMin > bboxMax)
    error('Mesh bounding box does not overlap the reference NIfTI volume.');
end

fprintf('Voxelizing bounding box [%d:%d, %d:%d, %d:%d]...\n', ...
    bboxMin(1), bboxMax(1), bboxMin(2), bboxMax(2), ...
    bboxMin(3), bboxMax(3));

%% Generate voxel centers within bounding box
[I,J,K] = ndgrid( ...
    bboxMin(1):bboxMax(1), ...
    bboxMin(2):bboxMax(2), ...
    bboxMin(3):bboxMax(3));

queryPoints = [I(:), J(:), K(:)];

%% Determine voxels enclosed by triangular mesh
inside = inpolyhedron(faces, verticesVoxel, queryPoints);

%% Insert reconstructed region into full-size NIfTI mask
mask = false(volSize);
maskLocal = reshape(inside, size(I));

mask( ...
    bboxMin(1):bboxMax(1), ...
    bboxMin(2):bboxMax(2), ...
    bboxMin(3):bboxMax(3)) = maskLocal;

fprintf('Mask contains %d voxels.\n', nnz(mask));

%% Visualize reconstructed mask
figure('Color','w');

midVoxel = round((bboxMin + bboxMax)/2);

slice(double(mask), ...
    midVoxel(2), ... % X corresponds to dimension 2 for MATLAB volume display
    midVoxel(1), ... % Y corresponds to dimension 1
    midVoxel(3));

axis equal tight
xlabel('Column');
ylabel('Row');zlabel('Slice');
title('Reconstructed brain mask');
colormap(gray);

%% Optional: compare reconstructed mask surface with original mesh
figure('Color','w');

% Reconstructed mask surface in voxel coordinates
p = patch(isosurface(mask,0.5));
p.FaceColor = [0.75 0.75 0.75];
p.EdgeColor = 'none';
p.FaceAlpha = 0.5;
hold on

% Original mesh transformed back to voxel coordinates
trisurf(faces, ...
    verticesVoxel(:,1), ...
    verticesVoxel(:,2), ...
    verticesVoxel(:,3), ...
    'FaceColor',[0.2 0.5 0.8], ...
    'EdgeColor','none', ...
    'FaceAlpha',0.35);

axis equal tight
xlabel('Dimension 1');
ylabel('Dimension 2');zlabel('Dimension 3');
title('Original mesh vs. reconstructed voxel mask');
camlight headlight
lighting gouraud
view(3)

%% Optional: save reconstructed mask as NIfTI
% Uncomment to write the mask using the spatial information from src_file.
%
output_file = fullfile('/Users/lampert.frederik/Documents/Actvities/InProgress/Canine_social_processing/data/sub-c01', 'reconstructed_brain_mask.nii');
outInfo = info;
outInfo.Datatype = 'uint8';
outInfo.BitsPerPixel = 8;
niftiwrite(uint8(mask), output_file, outInfo, 'Compressed', false);
