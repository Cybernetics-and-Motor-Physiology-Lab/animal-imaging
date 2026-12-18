% Script/steps to isolate brain from a T1 scan
%
% generate a 3d brain mesh from a T1 scan
% The output files of this script are 'can_xxxxx.stl' and 'can_xxxxx_smooth.stl'
%
% Dependencies:
%   - SPM12
%
% Created by: Dora Hermes & Kai Miller
% Adapted: Max van den Boom (Cybernetics and Motor Physiology Lab, Mayo Clinic, Rochester MN)
% Modified: Frederik Lampert
%%
clc; close all; clear all
% Load colormap
load '/Users/lampert.frederik/Documents/MyCodes/MATLAB/colormaps/loc_colormap.mat';

%% -------------- STEP:01 ROUGHLY ALIGN THE ATLAS BY SETTING THE ORIGIN ----------------
% Path to selected atlas template
atlas_population_template = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/nifti/atlas_coreg/Canine_population_template.nii';

% Display template and SET ORIGIN approximately to the same place as in subject MRI
spm_image('Display', atlas_population_template); % <-SAVE REORIENTATION MATRIX!!!

%% -------------- STEP:01.1 APPLY THE SAME SHIFT FOR LABEL MAP ----------------
% Path to selected atlas label map
atlas_labels = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/nifti/atlas_coreg/whole_atlas_cortical.nii';
% Load the transofrm MAT applied to atlas template
load(strrep(atlas_population_template, '.nii', '_reorient.mat'));

[data, hdr] = readVol(atlas_labels);
hdr.mat(1:3, 4) = hdr.mat(1:3, 4) + M(1:3, 4);
writeVol(strrep(atlas_labels, '.nii', '_moved.nii'), data, hdr.mat);
%% ------------- STEP:02 SPM - Coregister atlas to subject --------------
% Coregister (Estimate&Reslice) atlases to MRI scan Using SPM12
% Fixed image: reoriented and cropped subject MRI
% Moved image: population template
% Other : -none
% 
% atlas labels (whole_atlas_cortical.nii, etc.)
spm fmri


%% ------------- STEP:03 Install ANTs toolbox --------------
% Install ANTs from https://stnava.github.io/ANTs/
% Instructions for installation https://github.com/ANTsX/ANTs/wiki/Compiling-ANTs-on-Linux-and-Mac-OS

%% ------------- STEp:03.1 - ANTs - Register Atlas to Subject MRI:
% Instructions for registration: https://github.com/ANTsX/ANTs/wiki/Forward-and-inverse-warps-for-warping-images,-pointsets-and-Jacobians
%
% Open Terminal and paste following commands:
% 1) Register atlas templata to native MRI
%
% antsRegistrationSyN.sh \
%   -d 3 \
%   -f path/To/Subject/MRI \
%   -m path/To/Atlas/Population/Template \
%   -o path/To/Output/File/MovingToFixed
% 
% 2) Convert Atlas Labels to native space (using warp)
% 
% antsApplyTransforms \
%   -d 3 \
%   -i path/To/Atlas/labels \
%   -r path/To/Subject/MRI \
%   -t movingToFixed_1Warp.nii.gz \
%   -t movingToFixed_0GenericAffine.mat \
%   -o path/To/Output/File/MovingToFixed
%   -n NearestNeighbor

%%

brain = gifti('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Willie/imaging/nifti/derivatives/surface/brain_surface_native.gii');

% load the (coregistered) atlas parcellation
[data, hdr, poss] = readVol('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Willie/imaging/nifti/derivatives/ANTs/Johnson/warped/whole_atlas_cortical_desc-warped.nii');
% Get indices of backgorund
voxZero = data(:) == 0;
% Remove background
poss(:, voxZero) = [];
% Visually check if trnsform went alright 
viewGii(brain, poss, 'trans.7');
% Retieve only cortex
data2 = data(voxZero==0);

%%
tree = xml2struct('/Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Johnson_etal_2019_Canine_Atlas_correction/Canine-labels-update.xml');
refTable = readtable('/Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Johnson_etal_2019_Canine_Atlas_correction/CanineAtlas_reference_table_update.csv', 'FileType', 'text', 'Delimiter', ',');
roiStruct = [];
for iLabel = 1:length(tree.atlas.data.label)
    ll = tree.atlas.data.label{iLabel};

    roiStruct(str2double(ll.Attributes.index) + 1).code = str2double(ll.Attributes.index);
    if iLabel == 1
        roiStruct(str2double(ll.Attributes.index) + 1).name = ll.Text;
        roiStruct(str2double(ll.Attributes.index) + 1).hemi = '';
    else
        roiStruct(str2double(ll.Attributes.index) + 1).name = ll.Text(1:end - 2);
        roiStruct(str2double(ll.Attributes.index) + 1).hemi = ll.Text(end:end);
        
        % fix all typos
        roiStruct(str2double(ll.Attributes.index) + 1).name = strrep(roiStruct(str2double(ll.Attributes.index) + 1).name, 'osyvlia', 'osylvia');
        roiStruct(str2double(ll.Attributes.index) + 1).name = strrep(roiStruct(str2double(ll.Attributes.index) + 1).name, 'signmoide', 'sigmoide');
        roiStruct(str2double(ll.Attributes.index) + 1).name = strrep(roiStruct(str2double(ll.Attributes.index) + 1).name, 'speni', 'spleni');
        
        name = lower(roiStruct(str2double(ll.Attributes.index) + 1).name);
        name = strrep(name, 'gyrus ', '');
        name = strrep(name, ' gyrus', '');
        
        
        tIndex = find(strcmp(lower([refTable.FullName]), name));
        if length(tIndex) ~= 1
            tIndex = find(strcmp(lower([refTable.FullName]), ['area ' name]));
        end
        
        name = strrep(name, 'fissure', 'fissurae');
        if length(tIndex) ~= 1
            tIndex = find(strcmp(lower([refTable.FullName]), name));
        end
        if length(tIndex) ~= 1
            tIndex = find(strcmp(lower([refTable.FullName]), ['area ' name]));
        end
        
        % deliberately check with wrong spelling
        name = strrep(name, 'rae', 'rea');
        if length(tIndex) ~= 1
            tIndex = find(strcmp(lower([refTable.FullName]), name));
        end
        if length(tIndex) ~= 1
            tIndex = find(strcmp(lower([refTable.FullName]), ['area ' name]));
        end
        
        if length(tIndex) == 1
            roiStruct(str2double(ll.Attributes.index) + 1).csv_name = refTable.FullName{tIndex};
            roiStruct(str2double(ll.Attributes.index) + 1).abbr = refTable.Abbrev_{tIndex};
            roiStruct(str2double(ll.Attributes.index) + 1).lobe = strrep(refTable.Lobe{tIndex}, 'Occiptal', 'Occipital');
            refTable.Gyri{tIndex} = '';
        else
            roiStruct(str2double(ll.Attributes.index) + 1).csv_name = 'n/a';
            roiStruct(str2double(ll.Attributes.index) + 1).abbr = 'n/a';
            roiStruct(str2double(ll.Attributes.index) + 1).lobe = 'n/a';
        end
        
    end
end


% manual additions
roiStruct(2).csv_name = 'Area fissurae calloso-marginalis';
roiStruct(2).abbr = 'FCM';
roiStruct(2).lobe = 'Cingulate';
roiStruct(3).csv_name = 'Area fissurae calloso-marginalis';
roiStruct(3).abbr = 'FCM';
roiStruct(3).lobe = 'Cingulate';

roiStruct(70).csv_name = 'Area fissurae lateralis';
roiStruct(70).abbr = 'FL';
roiStruct(70).lobe = 'Occipital';
roiStruct(71).csv_name = 'Area fissurae lateralis';
roiStruct(71).abbr = 'FL';
roiStruct(71).lobe = 'Occipital';

roiStruct(122).csv_name = 'Area fissurae lateralis';
roiStruct(122).abbr = 'FL';
roiStruct(122).lobe = 'Parietal';
roiStruct(123).csv_name = 'Area fissurae lateralis';
roiStruct(123).abbr = 'FL';
roiStruct(123).lobe = 'Parietal';

roiStruct(72).csv_name = 'Area fissurae suprasplenialis';
roiStruct(72).abbr = 'FO';
roiStruct(72).lobe = 'Occipital';
roiStruct(73).csv_name = 'Area fissurae suprasplenialis';
roiStruct(73).abbr = 'FO';
roiStruct(73).lobe = 'Occipital';

roiStruct(124).csv_name = 'Area fissurae suprasplenialis';
roiStruct(124).abbr = 'FN';
roiStruct(124).lobe = 'Parietal';
roiStruct(125).csv_name = 'Area fissurae suprasplenialis';
roiStruct(125).abbr = 'FN';
roiStruct(125).lobe = 'Parietal';

roiStruct(102).lobe = 'Occipital';
roiStruct(103).lobe = 'Occipital';

roiStruct(150).lobe = 'Temporal';
roiStruct(151).lobe = 'Temporal';


% debug, corrective
roiStruct(66).lobe = 'Occipital';
roiStruct(67).lobe = 'Occipital';
roiStruct(84).lobe = 'Occipital';
roiStruct(85).lobe = 'Occipital';
%% 
% for each vertex find the voxel that is the closest (limited to 5mm) and assigned the corresponding atlas value (and lobe)

vertex_labels = nan(size(brain.vertices, 1), 1);
vertex_lobe = nan(size(brain.vertices, 1), 1);

allowDist = 5; % in mm

% loop over the vertices
tic
for iVert = 1:size(brain.vertices, 1)
    dist = (brain.vertices(iVert, 1) - poss(1, :)) .^ 2 + ...
           (brain.vertices(iVert, 2) - poss(2, :)) .^ 2 + ...
           (brain.vertices(iVert, 3) - poss(3, :)) .^ 2;
    [val, index] = min(dist);
    if val < allowDist ^ 2
        vertex_labels(iVert) = data2(index);
        
        if vertex_labels(iVert) + 1 <= length(roiStruct)
            lobe = roiStruct(vertex_labels(iVert) + 1).lobe;
            if strcmp(lobe, 'Cingulate')
                vertex_lobe(iVert) = 1;
            elseif strcmp(lobe, 'Frontal')
                vertex_lobe(iVert) = 2;
            elseif strcmp(lobe, 'Occipital')
                vertex_lobe(iVert) = 3;
            elseif strcmp(lobe, 'Parietal')
                vertex_lobe(iVert) = 4;
            elseif strcmp(lobe, 'Temporal')
                vertex_lobe(iVert) = 5;
            elseif strcmp(lobe, 'Sensory-motor')
                vertex_lobe(iVert) = 6;
            elseif strcmp(lobe, 'Subcortical')
                vertex_lobe(iVert) = 7;
            end
        end
    end
end
toc

fname = 'brain_withVertexLabels.mat';
% save(['/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering' filesep fname], ...
%     'brain', 'roiStruct', 'vertex_labels', 'vertex_lobe');

%%
%
fname = 'brain_withVertexLabels.mat';
load(['/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/' filesep fname], ...
    'brain', 'roiStruct', 'vertex_labels', 'vertex_lobe');
viewGii(brain, brain.vertices(~isnan(vertex_labels), :), 'trans.7');


% load native electrodes
electrodes = readtable('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering/electrode_positions.txt', ...
                       'FileType', 'text', 'Delimiter', '\t', 'TreatAsEmpty', {'N/A', 'n/a'}, 'ReadVariableNames', true);
elecPositions = [electrodes.PosX electrodes.PosY electrodes.PosZ];

figure;
figHandle = plot(brain);
toolConfig = {};
toolConfig.overlay1             = vertex_lobe;
toolConfig.overlay1PosEnabled   = 1;
toolConfig.overlay1PosColormap  = 'cm_angle'; %'Eigen';
toolConfig.overlay1PosMin       = 1;
toolConfig.overlay1PosMax       = 6;
toolConfig.overlay1NegEnabled   = 0;


toolConfig.pointSet1                = elecPositions;
toolConfig.pointSet1Type            = 'disks';
toolConfig.pointSet1ProjectToHull   = 1;
toolConfig.pointSet1Size            = .8;
toolConfig.pointSet1Color           = [1 1 1];
toolConfig.pointSet1DiskEdgeColor   = [0 0 0];
toolConfig.pointSet1DiskEdgeWidth   = .5;
%toolConfig.pointSet1Text            = electrodes.name;
%toolConfig.pointSet1Text            = string(1:length(electrodes.name));
%toolConfig.pointSet1Text            = strcat(string(1:length(electrodes.name)), " - ", string(electrodes.name)');
toolConfig.pointSet1TextColor       = [0 0 0];
toolConfig.pointSet1TextSize        = 14;

toolConfig.camPos                   = [457.3412, 196.2106, 370.9909];
toolConfig.camTarget                = [-2.4583, 10.2871, -3.8411];
toolConfig.camUp                    = [-0.55915, -0.22559, 0.79779];
toolConfig.camVA                    = 3.9721;

%toolConfig.pointSet1            = brain.vertices(1:10:end, :);
toolConfig.pointSet1Text        = string(vertex_lobe(1:10:end));
toolConfig.hideToolWindow           = 1;
% mx.three_dimensional.giftiTools(figHandle, toolConfig);
giftiTools(figHandle, toolConfig);
