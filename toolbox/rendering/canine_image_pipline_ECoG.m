clear all; close all; clc
% ####### Overview ##########
% 
% This script provides a step-by-step pipeline for extracting electrode positions and generating 3D renderings. It assumes that preliminary imaging steps have already been completed.
% 
% Prerequisites
% 
% Before running this script, ensure that the following preprocessing steps have been completed:
% 
% 1. Run the canine_image_pipeline_general.m script to perform the basic imaging steps.
% 2. Segment the brain using 3D Slicer, ensuring that non-brain structures are excluded.
% 3. Prepare the required data, including the NIfTI files containing electrode segmentations.
% Workflow Steps
% 
% Step 1: Load Required Data
%   Import segmented electrode positions from NIfTI files.
%   Load relevant metadata and transformation matrices if required.
% Step 2: Extract Electrode Positions
%   Identify connected components within the segmented volume.
%   Compute the center coordinates of each electrode.
% Step 3: Generate Renderings
%   Visualize extracted electrode positions in 3D.
%   Overlay electrode locations onto the brain segmentation.
%   Apply appropriate transformations for accurate spatial alignment.
% Step 4: Save & Export Results
%   Store electrode positions as a .tsv file for further processing.
%   Save visual renderings for documentation and validation.
%   Ensure outputs follow BIDS-compliant electrode format.
% 
% Authorship & Versioning
%   Created by: Frederik Lampert, Mayo Clinic, 2025
%   Last Updated: 2025

%% ------------- STEP:00 LOAD SEGMENTED BRAIN --------------
% Specify the path to the segment nii file 
brain_segment_file = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/brain-label.nii';
% Extract brain surface from the nii brain segment
cortex = canine_segment(1, brain_segment_file);
% Load colormap
load '/Users/lampert.frederik/Documents/MATLAB/Colormaps/loc_colormap.mat';
%% ------------- STEP:01 - EXTRACT SEGMENTED SURFACE INTO GIFTI FILE ----------------
% Set up spm job
matlabbatch{1}.spm.util.render.extract.data = {[brain_segment_file ',1']};
matlabbatch{1}.spm.util.render.extract.mode = 3;
matlabbatch{1}.spm.util.render.extract.thresh = 0.5;

% Run spm to extract surface into GIFTI file
spm_jobman('run', matlabbatch);

%% --------------- STEP:02.1 - SEGMENT THE LEADS USING 3D SLICER ------------
% ↓↓↓↓ from MAX ↓↓↓↓
% Using Slicer3D, the post-op CT (coregistered to the pre-op T1) was visually inspected and the electrodes on each of the each grids, the
% ground pole, the lead wires and screws were identified and marked as seperate segments in the volume data. The
% resulting segments were exported (1) to segment nifti file (.../all_segments.nii) that holds all elements, 
% and (2) to seperate segment nifti files, where each file contains specific elements (such as only one grid). This script reads a grid
% segment nifti file and determines, based on the header information, the center of each electrode in native space. The result is stored
% as a tab seperated file so it can be reordered and combined to produce the BIDS compliant _electrodes.tsv file.

%% ------------- STEP:02.2 - EXTRACT ELECTRODE POSITIONS ----------------
% frontal_el = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering/segmentations/frontal.nii';
% temporal_el = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering/segmentations/temporal.nii';
% occipital_el = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering/segmentations/occipital.nii';
% electrode_segments = {frontal_el, temporal_el, occipital_el};

strip1 = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/electrodes-frontal-label.nii';
strip2 = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/electrodes-temporal-label.nii';
strip3 = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/electrodes-occipital-label.nii';

electrode_segments = {strip1, strip2, strip3};

% currently pixels are connected if their faces touch, to change go to extract electrode function and change bwlabeln parameter
[centers, labels] = extract_electrodepos(electrode_segments); 

%% -------------- STEP:03.1 - VISUALIZE & SAVE ELECTRODES POSITIONS, DEBUG, INSPECT ON BRAIN --------
% Specify view for figure
th=-90; phi=45;
offset = 0.5; % Default plot offset

% CTMR Visualization
figure('Position', [200 150 1300 800]) 
ctmr_gauss_plot(cortex,[0 0 0],0)
FL_label_add_popout(centers,[], th,phi)
set(gcf,'color','w')

% Load Gifti brain
gifti_brain = gifti('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/brain-label.surf.gii');
% Apply the offset to all electrode positions
a_offset=offset*max(abs(centers(:,1)))*[cosd(th-90)*cosd(phi) sind(th-90)*cosd(phi) sind(phi)];
adjusted_centers = centers + repmat(a_offset,size(centers,1),1);
% Gifti visulaization
viewGii(gifti_brain, adjusted_centers, labels, 'showDisks1', 'PointProject')  %%% in viewGii at line 327 set 'ProjectToHull' = 0
% viewGii(gifti_brain)

%% -------------- STEP:03.2 - SAVE ELECTRODE POSITIONS INTO TSV ---------
% Save postions into a table
all_contacts = table(centers(:, 1), ...         % X positions
                     centers(:, 2), ...         % Y positions
                     centers(:, 3), ...         % Z positions
                    'RowNames', string(labels), ...
                    'VariableNames', {'PosX', 'PosY', 'PosZ'});

postions_file_name = [ '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging',...
   filesep 'all_contacts_pos' '.txt'];
% Export electrode positions into TSV
writetable( all_contacts, postions_file_name, 'Delimiter', 'tab', 'WriteRowNames',true)

% OPEN THE TXT FILE AND MANUALY CHANGE THE ORDER OF THE LOCATIONS 
% to correspond with the actual numbering of the contacts

% !!!!! REMOVE INACTIVE ELECTRODES FROM THE LIST !!!!!
% Remove inactive electrodes if necessary since CorTec 
% grids have 12 electrodes but sense only from 10
clear positions_file_name

%% ----------------- STEP:03.3 - CHECK ADJUSTED POSTIONS ---------
postions_file_name ='/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/ECoG_electrode_pos.txt';
electrod_pos = readtable(postions_file_name);
locs = [electrod_pos.PosX, electrod_pos.PosY, electrod_pos.PosZ];

% CTMR Visualization
th=90; phi=45;
figure('Position', [200 150 1300 800]) 
% ctmr_gauss_plot(cortex,[0 0 0],0)
ctmr_surf(cortex,1);
FL_label_add_popout(locs,[], th, phi,0.12,18)
set(gcf,'color','w')
fontsize(12,'points')
%% --------------- STEP:03.4 - SAVE BRAIN AND ELECTODES INTO A MAT FILE -----------
rendering_file_name = ['/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka', filesep, ...
    'mushka_brain' '.mat'];
save(rendering_file_name,'cortex','locs')


%% ---------------- STEP:09 - MAP THE BRAIN ONTO THE CORTICAL ATLAS --------------- 
% load the (coregistered) atlas parcellation
[data, hdr, poss] = readVol('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/nifti/atlas_coreg/whole_atlas_cortical_moved.nii');
voxZero = data(:) == 0;
poss(:, voxZero) = [];
data2 = data(voxZero==0);

%% --------------- STEP:10 - SAVE BIDS COMPLIANT ELECTRODE POSITIONS -----------
elecDia =  1.6;
elecArea = pi * (elecDia / 2 ) ^ 2;
electrodes.size = repmat(elecArea, size(all_contacts, 1), 1);
