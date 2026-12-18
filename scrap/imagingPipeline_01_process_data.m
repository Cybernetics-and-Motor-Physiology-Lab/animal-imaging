%% imagingPipeline_01_process_data
% Example preprocessing workflow for the imagingPipeline class.
%
% Before running:
%   1. Replace the toolbox placeholders below with local installations.
%   2. Set subjectID.
%   3. Place atlas files under the selected data root or update the examples.
%   4. Review each interactive step before continuing.
%
clear; close all; clc;
%% Paths
addpath(genpath('path/to/animal-imaging'));
addpath(genpath('path/to/dicm2nii'));
addpath(genpath('path/to/bids-matlab'));
addpath(genpath('path/to/cprintf'));
addpath(genpath('path/to/progressbar'));
addpath(genpath('path/to/printstruct'));
% ANTs is detected/configured later with pipe.specifyANTsDirectory().
%% ~~~~~~~~~~ STEP 00: Initialize/load pipeline ~~~~~~~~~~~
    subjectID = "01";
        % Specify the root directory - in this directory outputs of the imaging
        % pipeline will be stored in ./nifti folder
    selectedDir = uigetdir(pwd, 'Select root directory for imaging studies');
    if isequal(selectedDir, 0)
        error('No root directory selected.');
    end
        % Initialize the imaging pipeline object
    if isfile(fullfile(selectedDir,subjectID + "_pipe.mat")) % If there is already an existing pipeline load it
        % pipe.load(fullfile(selectedDir,'imagePipeline.mat'));
        temp = load(fullfile(selectedDir,subjectID + "_pipe.mat"));
        pipe = temp.obj;
        clear temp
    else % If not initialize the image pipeline
        pipe = imagingPipeline(selectedDir); %Construct the class all the properties and etc.
    end
    
    pipe.subjectID = string(subjectID);

%% ~~~~~~~~~~ STEP 01: Convert DICOMs to NIFTIs ~~~~~~~~~~~
% Step 1 of the canine imaging pipeline
% convert DICOM files into Nifti files
% Prerequisites:
% 1. dcm2nii : https://www.mathworks.com/matlabcentral/fileexchange/42997-xiangruili-dicm2nii/files/dicm2nii.m
% 2. Matlab's Image Processing Toolbox (for reading and writing nifti files)
    
%% 0.1.1 Set DICOM dir and look for the DICOM data
    pipe = pipe.specifyDICOM_dir(fullfile(selectedDir,"DICOM")); %  Select DICOM directory
    % Track DICOM series
    pipe = pipe.trackDICOMs();

%% 0.1.2 Create  BIDS structure from the DICOM data
% Creates an UI that will plot the data tree and checkmarks to them if they
% should be included or not and saves into the obj. properties 
    pipe = pipe.organizeDicomToBids();

%% 0.1.3 Converts the selected data into Nifti 
    pipe = pipe.convertDicomToNifti(pipe.DICOM_to_BIDS_conversion_map);

%% 0.1.4 Initialize the BIDS struct
    pipe = pipe.initializeBIDS();

%% Save Pipe
    pipe.savePipe();

%% ~~~~~~~~~~ STEP 02: Reorient and align the NIFTIs ~~~~~~~~~~~
% Step 2 of the canine imaging pipeline
% Reorients the NIfTis into standard imaging plane and sets the origin to
% approximately the same place
% Prerequisites:
% 1. SPM
% 2. BIDS_matlab

% 0.2.1 Reorient the NIfTIs
    pipe = pipe.reorientNIFTIs();

%% 0.2.2: Align the images by Setting the origin
% Ideally to the bone about the cerebellum, as this is a good
% reference point both in MRI and CT
    pipe = pipe.setOrigin(fullfile('derivatives','reoriented'));

%%  ~~~~~~~~~~ STEP 03: CROP THE IMAGES USINNG 3D SLICER ------------------
% Step 3 of the canine imaging pipeline
% Crop the reoriented NIfTis so the ROI (brain area)
% Prerequisites:
% 1. 3D Slicerr
    % Initialize empty structure to which cropped images will be saved
    pipe.copyFolderStructure(pipe.nifti_raw,fullfile('nifti','derivatives','cropped'));
%%  ~~~~~~~~~~ STEP 04: COREGISTER THE IMAGES ------------------
% Coregister images so they are all in alignment
% Prerequisites:
% 1. SPM
%% 0.4.1 Coregister images within session
    pipe = pipe.alignWithinSession(fullfile('derivatives','cropped'));

%% 0.4.2 Coregister & Reslice images to preop T1w 
    pipe = pipe.coregisterToReference(fullfile(pipe.nifti_derivatives,'cropped'), []);

%%  ~~~~~~~~~~~~~~~~~~~~~~~~~~ Add Atlases and their files ~~~~~~~~~~~~~~~~
    % Example of specifying files for Johnson atlas 
    % Johnson, P. J., Luh, W. M., Rivard, B. C., Graham, K. L., White, A., FitzMaurice, M., Loftus, J. P., & Barry, E. F. (2020). Stereotactic Cortical Atlas of the Domestic Canine brain. Scientific reports, 10(1), 4781. https://doi.org/10.1038/s41598-020-61665-0
    pipe = pipe.addAtlas();
    pipe = pipe.selectAtlas();
    pipe.atlases.Johnson.template = fullfile(pipe.dataRoot,'atlases','Shared_template_combined_atlas','Canine_population_template.nii');
    pipe.atlases.Johnson.labels = fullfile(pipe.dataRoot,'atlases','Johnson_etal_2019_Canine_Atlas_correction','Canine-labels-update.xml');
    pipe.atlases.Johnson.masks.cortical = fullfile(pipe.dataRoot,'atlases','Shared_template_combined_atlas','Johnson','whole_atlas_cortical.nii');
    pipe.atlases.Johnson.masks.subcortical = fullfile(pipe.dataRoot,'atlases','Shared_template_combined_atlas','Johnson','whole_atlas_cortical_subcortical.nii');
     % Add Czeibert atlas
     % Czeibert, K., Andics, A., Petneházy, Ö., & Kubinyi, E. (2019). A detailed canine brain label map for neuroimaging analysis. Biologia futura, 70(2), 112–120. https://doi.org/10.1556/019.70.2019.14
    pipe = pipe.addAtlas();
    pipe = pipe.selectAtlas();
    pipe.atlases.Czeibert.template = fullfile(pipe.dataRoot,'atlases','Shared_template_combined_atlas','Czeibert','CzeibertToJhonsonWarped.nii');
    pipe.atlases.Czeibert.labels = fullfile(pipe.dataRoot,'atlases','Czeibert_Canine_Brain_Map','Brain_labels.txt');
    pipe.atlases.Czeibert.masks = fullfile(pipe.dataRoot,'atlases','Shared_template_combined_atlas','Czeibert','warped_CzeibertToJhonson_labels.nii');

    %%  ~~~~~~~~~~ STEP 05: SEGMENT IMAGES ------------------
% Segment images based on the tissue-probability maps
% Other possibility is to segment the tissue manually using 3D Slicer/ITK snap
% Prerequisites:
% 1. SPM
% 2. TPM map
    pipe = pipe.addAtlas();
    pipe = pipe.selectAtlas();
    pipe.atlases.Nitzsche.TPM = fullfile(pipe.dataRoot,'atlases','Nitzsche_Stereotaxic_Canine_Atlas','canine_TPM.nii');
    % Nitzsche atlas
    % Nitzsche, B., Boltze, J., Ludewig, E., Flegel, T., Schmidt, M. J., Seeger, J., Barthel, H., Brooks, O. W., Gounis, M. J., Stoffel, M. H., & Schulze, S. (2019). A stereotaxic breed-averaged, symmetric T2w canine brain atlas including detailed morphological and volumetrical data sets. NeuroImage, 187, 93–103. https://doi.org/10.1016/j.neuroimage.2018.01.066
    %%
    pipe = pipe.segmentTissue();

%%  ~~~~~~~~~~ STEP 06: SKULL STRIP IMAGES ------------------
% Mask and clip the MRI data only to brain based on the tissue-probability maps
% Prerequisites:
% 1. brain Mask
    %% Create brain Mask
    pipe = pipe.createBrainMask(); % Manually adjust it in 3D slicer if needed
   
    %% Apply brain Mask and skull strip
    pipe.brainMask = '.../nifti/derivatives/masks/XX_brain_mask_Nitzsche.nii';
    pipe = pipe.stripSkull(pipe.brainMask);

%%  ~~~~~~~~~~ STEP 07: NORMALIZE SKULL STRIPPED IMAGES ------------------
% Normalize the skull stripped images to the brain atlas
% Prerequisites:
% 1. brain Atlas
% 2. ANTs
    pipe = pipe.selectAtlas();
    pipe = pipe.specifyANTsDirectory();

    %% Normalize skull stripped subject reference to Canine Template
    % Add the skull stripped image 
    skullStrippedT1 = '.../nifti/derivatives/skullStripped/preop/anat/skullStripped_XXX_ses-preop_acq-XXX_T1w.nii';
    pipe.referenceImages.skullStrippedReference = skullStrippedT1;
    template = pipe.atlases.Czeibert.template;
    % template = pipe.atlases.Johnson.template;
    pipe = pipe.ANTs_registration(template,skullStrippedT1);

    %% Warp canine label map onto the subject space
    moving = pipe.atlases.Czeibert.masks;
    % moving = pipe.atlases.Johnson.masks.cortical;
    fixed = pipe.referenceImages.skullStrippedReference;
    pipe = pipe.ANTs_applyTransform(moving,fixed,[],[],true);

%% ~~~~~~~~~~~~~~~~~~~~~~~~ SAVE PIPE ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    pipe.savePipe();