clear all; close all; clc
%% ---------- Specify paths --------------
pathStr = [pathsep, path, pathsep];
if contains(pathStr, [pathsep, '/Users/lampert.frederik/Documents/MATLAB/spm'], 'IgnoreCase', ispc) == 0
   addpath '/Users/lampert.frederik/Documents/MATLAB/spm'; % if spm not on path add it to path
end
addpath(genpath('/Users/lampert.frederik/Documents/MATLAB/MRIcroS')); % Add MRIcroS for visualizations
clear pathStr
%% ----------- STEP:00 - Specify paths to CT and MRI data ---------
% PREREQUISTION: Convert imaging data to nifti using MRIcroGL
preop_CT_pth = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/nifti/preop_CT.nii';
% preop_MRI_pth = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/nifti/preop_MRI.nii';
stereo_plan_MRI_pth = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/nifti/MRI.nii';
postop_CT_pth = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/nifti/postop_CT.nii';
image_pths = {preop_CT_pth stereo_plan_MRI_pth postop_CT_pth}; %preop_MRI_pth

%% ----------- STEP:00.01 - Check the nifti data ---------
nii_viewer(image_pths{3}); % from dicm2nii toolbox
%% --------- STEP:01 - REORIENT data to CORRECT ANATOMICAL PLANES -----
% PREREQUISTION: Open data in Slicer and reorient to appropraite axis

% Trnas Mat 1 - flips YZ coordinates and mirrors X coordinates
transMat1 = [-1 0 0 0; ...
    0 0 1 0; ...
    0 1 0 0 ; ...
    0 0 0 1];

% Trnas Mat 2 - flips YZ and reverse Z coordinates
transMat2 = [1 0 0 0; ...
    0 0 1 0 ; ...
    0 -1 0 0 ; ...
    0 0 0 1 ];

    %%  STEP:01.1 - Reorient the preop CT
    [vol_data, vol_hdr] = readVol(preop_CT_pth); % Load scans
    preop_CT_newMat = vol_hdr.mat * transMat1;
    % correct scale values (not isotropic)
    v1 = preop_CT_newMat(3, 2);         v2 = preop_CT_newMat(2, 3);
    preop_CT_newMat(2, 3) = v1;    preop_CT_newMat(3, 2) = v2;
    writeVol(strrep(preop_CT_pth, '.nii', '_reoriented.nii'), vol_data, preop_CT_newMat);
    
    %% STEP:01.2 - Reorient the postop CT
    [vol_data, vol_hdr] = readVol(postop_CT_pth); % Load scans
    postop_CT_newMat = vol_hdr.mat * transMat1;
    v1 = postop_CT_newMat(3, 2);         v2 = postop_CT_newMat(2, 3);
    postop_CT_newMat(2, 3) = v1;    postop_CT_newMat(3, 2) = v2;

    writeVol(strrep(postop_CT_pth, '.nii', '_reoriented.nii'), vol_data, postop_CT_newMat);
    
    
    %% STEP:01.3 - Reorient the stereo_plan_MRI
    % Reorient the preop_MRI
    % [vol_data, vol_hdr] = readVol(preop_MRI_pth); % Load scans
    % preop_MRI_newMat = vol_hdr.mat * transMat2;
    % % correct scale values (not isotropic)
    % v1 = preop_MRI_newMat(3, 2);         v2 = preop_MRI_newMat(2, 3);
    % preop_MRI_newMat(2, 3) = v1 * -1;    preop_MRI_newMat(3, 2) = v2 * -1;
    % writeVol(strrep(preop_MRI_pth, '.nii', '_reoriented.nii'), vol_data, preop_MRI_newMat);
    [vol_data, vol_hdr] = readVol(stereo_plan_MRI_pth); % Load scans
    stereo_plan_MRI_newMat = vol_hdr.mat * transMat2;
    % correct scale values (not isotropic)
    v1 = stereo_plan_MRI_newMat(3, 2);         v2 = stereo_plan_MRI_newMat(2, 3);
    stereo_plan_MRI_newMat(2, 3) = v1 * -1;    stereo_plan_MRI_newMat(3, 2) = v2 * -1;
    writeVol(strrep(stereo_plan_MRI_pth, '.nii', '_reoriented.nii'), vol_data, stereo_plan_MRI_newMat);

%% ---------- STEP:02 ROUGHLY ALIGN THE IMAGES BY SETTING THE ORIGIN -----------------------
% Set approximately same origin for all of the images

% ---------- MANUALLY FOR EVERY IMAGE -------------------
% spm_image('Display'); % Run sequentialy for all the imaging modalities and SAVE the reorient matrix

% ---------- In LOOP for specified image paths -----------
close all
for i = 1:length(image_pths)
    reorient_img_pth = strrep(image_pths{i}, '.nii', '_reoriented.nii');
    disp(['Slect origin for ' reorient_img_pth]);
    % Open the SPM GUI for the selected file
    spm_image('Display', reorient_img_pth);
    % Pause to ensure the GUI is fully loaded
    pause(1);
    % Initialize the flag
    setappdata(gcf, 'ContinueFlag', false);
    % Track the Set Origin buttnon and open new image
    trackReorientButton(gcf,reorient_img_pth);
    while ~getappdata(gcf, 'ContinueFlag')
        pause(0.1);
    end
    % Reset the flag
    setappdata(gcf, 'ContinueFlag', false);
end
% Close the figure after the loop
close(gcf);
disp('Origin was set for all images...');

%% --------------- STEP:03 CROP THE IMAGES USINNG 3D SLICER -------------------
for i = 1:length(image_pths)
    cropped_img_pth{i} = strrep(image_pths{i}, '.nii', '_reoriented_cropped.nii');
end

%% --------------- STEP:04 - COREGISTER & RESLICE IMAGES -----------
% Coregister and reslice preop and postop CT images to MRI scan
% Using SPM12
spm fmri

%% --------------- STEP:05 - SEGMENT THE BRAIN USING 3D SLICER ------------
% Using Slicer3D, the brain was manually segmented by following steps
%   1. Load coregisterd preop CT, and preopMRI
%   2. Apply threshold to detect the skull
%   3. Using Island functionality delete the small parts
%   4. Using Wrap Surface Soldify fill cavity get a rough surface of the
%   brain  Largest cavity, tick Split cavities, set split cavities to ~10mm, click Apply
%   5. (Optional) Export segmentation to binary label map and label map to nifti file for clipping the cranial cavity ROI
%   from MRI  and/or save as './brain_cavity_mask.nii' (see 'mask_filepath' variable below)
%   5. Manually segment out the sulci (if using clipped ROI usse threshold)
%   6. Export segmented brain to binary label map
%   7. Export label map to nifti file 

% ------------- STEP:05.1 CLIP MRI IMAGE BY APPLYING MASK --------------
outputSuffix = 'brain_cavity_ROI';

% path to the mask
mask_filepath = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/rendering/segmentations/brain_cavity_mask.nii';
% path to the MRI T1 (MPRAGE) scan
t1_filepath = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Strelka/imaging/nifti/stereo_plan_MRI_reoriented_cropped.nii';                   

% Extract the brain from the T1 by applying the manually made mask
% load the orgininal T1
t1_header = spm_vol(t1_filepath);
t1_data = spm_read_vols(t1_header);

% load manually made mask, produced using slicer3D
mask_header = spm_vol(mask_filepath);
mask_data = spm_read_vols(mask_header);
clear mask_header;

% remove the parts outside of the mask
data_out = t1_data;
data_out(mask_data == 0) = 0;

% write the clipped volume data to a new nifti
new_vol = struct();
new_vol.fname = strrep(t1_filepath, '.nii', ['_', outputSuffix, '.nii']);
new_vol.dim = size(data_out);
new_vol.dt = [spm_type('float32') 0]; % little endian (0)
new_vol.mat = t1_header.mat;
V = spm_create_vol(new_vol);
spm_write_vol(V, data_out);
% Path to masked MRI Image
masked_t1 = strrep(t1_filepath, '.nii', ['_', outputSuffix, '.nii']);


%% --------------- STEP:06 - VISUALIZE THE SEGMENTED BRAIN ------------
% Using MRIcroS
MRIcroS('closeAllItems');
MRIcroS('addLayer',masked_t1,0.5,3,95,1); % Create mesh from the skullStripped MRI
MRIcroS('vertexColorBrightness',1,0.4,1)
loc_view(90,45)
%% Alternatively using CTMR function
% Load segmented brain
% Specify the path to the segment nii file
brain_segment_file = '/Users/lampert.frederik/Documents/Mayo/CorTec/data/Mushka/imaging/segmentations/brain-label.nii';
% Extract brain surface from the nii brain segment
cortex = canine_segment(1, brain_segment_file);
% Load colormap
load '/Users/lampert.frederik/Documents/MyCodes/MATLAB/colormaps/loc_colormap.mat';

% Plot the brain
ctmr_surf(cortex,0.7,cm)
loc_view(-120,45)

%% ------------- STEP:6.1 (Billy) - VISUALIZE THE SEGMENTED STRUCTURES ------------
% Load segmented brain and structures
load('/Users/lampert.frederik/Documents/Mayo/CorTec/data/Billy/imaging/rendering/brain_segments.mat');

ctmr_surf(BRAIN,0.5);
loc_view(-120,45)
roi_surface_add_canine(LANT,-2);
roi_surface_add_canine(RANT,-1);
roi_surface_add_canine(HIPPO,1);
axis tight
legend({'Cortex';'Left ANT';'Right ANT';'Hippocampus'});
%% ----------------- FUNCTIONS -----------------
function trackReorientButton(hFig,img_pth)
    % Helper function to Track "SetOrigin" button in SPM
    % Find the "SetOrigin" button handle
    hButton = findall(hFig, 'Type', 'uicontrol', 'String', 'Reorient...');
    if isempty(hButton)
        error('SetOrigin button not found!');
    end

    % Get the existing callback (if any)
    existingCallback = get(hButton, 'Callback');

    % Create a new callback function
    function newCallback(src, event)
        setappdata(hFig, 'ContinueFlag', true); % Update the variable when the button is pressed
        disp(['Origin was set for ' img_pth]);
        
        % Call the existing callback, if it exists
        if ~isempty(existingCallback)
            if isa(existingCallback, 'function_handle')
                existingCallback(src, event);
            elseif iscell(existingCallback)
                feval(existingCallback{:}, src, event);
            else
                eval(existingCallback); % Fallback for string callbacks
            end
        end
    end

    % Set the new callback for the button
    set(hButton, 'Callback', @newCallback);

    % Inform the user
    disp(['Tracking the "Reorient..." button. Specify orgin of the data, then ' ...
        'press "Set Origin" and "Reorient" it to update the image.']);
end