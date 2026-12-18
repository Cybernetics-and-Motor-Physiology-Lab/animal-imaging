%% imagingPipeline_02_electrode_localization
% Example ECoG/DBS electrode-localization workflow.
%
% Replace all path placeholders with dataset-specific paths before running.
% Several steps are interactive and rely on external toolboxes listed below.
%
clear; close all; clc;
%% Paths
addpath(genpath('path/to/animal-imaging'));
addpath(genpath('path/to/bids-matlab'));
addpath(genpath('path/to/cprintf'));
addpath(genpath('path/to/progressbar'));
addpath(genpath('path/to/printstruct'));
addpath(genpath('path/to/Paper_Hermes_2010_JNeuroMeth'));
% Configure external binaries separately if they are not already on PATH.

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


%% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~~~~~~~~~ ECoG localization Pipeline ~~~~~~~~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
%% ------------- STEP:0.1 - EXTRACT SURFACE INTO GIFTI FILE  --------------
% 0.1.1 Select file (preferably label mask ort segment) for surface extraction into .gii
    segment = '.../imaging/nifti/derivatives/masks/XXX_brain_mask.nii';
    pipe = pipe.extractSurface(segment);

    %%  Extract brain mesh from the brain segment using ctmr package
    labelIdx = 1;
    cortex = nifti_to_surf(labelIdx, segment);
    clear labelIdx

%% ------------- STEP:0.2 - EXTRACT ELECTRODE POSITIONS  ------------------
%% 0.2.0)  Segment electrodes Using 3D Slicer
% In 3D slicer load the coregistered postop CT, by applying thresholding and
% segment tool mark the electrode positions
    current_dir = (pwd);
    cd(pipe.nifti_derivatives);    % Switch to subject folder for easier searching of files
%% 0.2.1) select electrodes from ct
    % CTMR package
    % Need to download ECoG electrode localization toolbox ctmr package from
    % https://github.com/dorahermes/Paper_Hermes_2010_JNeuroMeth.git
    ctmr();  % save image: saves as nifti hdr and img files

%% 3) sort unprojected electrodes
    % loads img file with electrodes from previous step
    % saves as electrodes_locX;
    % if electrode is sitting on top of another, after assigning numbers,
    % change into NaN:
    sortElectrodes();

%% 3.1) If more than 1 localization : Aggregate all electrodes into one mat file
    frontal = load('.../nifti/derivatives/electrodePositions/electrodes_frontal.mat');
    temporal = load('.../nifti/derivatives/electrodePositions/electrodes_temporal.mat');
    occipital = load('.../nifti/derivatives/electrodePositions/electrodes_occipital.mat');
    elecmatrix=[frontal.elecmatrix(1:end,:);...
        temporal.elecmatrix(1:end,:);...
        occipital.elecmatrix(1:end,:)];
    % save matrix
    save('./electrodePositions/electrodes_loc_all.mat','elecmatrix');
    clear frontal temporal occipital
%% 4) Map electrodes 2 surface
    % electrodes2surf(subject,localnorm index,do not project electrodes closer than 3 mm to surface)
    % electrodes2surf(
        % 1: subject
        % 2: number of electrodes local norm for projection (0 = whole grid)
        % 3: 0 = project all electrodes, 1 = only project electrodes > 3 mm
        %    from surface, 2 = only map to closest point (for strips)
        % 4: electrode numbers
        % 5: (optional) electrode matrix.mat (if not given, SPM_select popup)
        % 6: (optional) surface.img (if not given, SPM_select popup)
        % 7: (optional) mr.img for same image space with electrode
        %    positions
    % saves automatically a matrix with projected electrode positions and an image
    % with projected electrodes
    % saves as electrodes_onsurface_filenumber_inputnr2
    electrodes_all = '.../nifti/derivatives/electrodePositions/electrodes_loc_all.mat';
    surface_mask= '.../nifti/derivatives/segmentation/manual/cortex.nii';
    anat_file = '.../nifti/derivatives/skullStripped/preop/anat/skullStripped_sub-XX_ses-preop_acq-XXX_T1w.nii';
    N_localNorm = 4; proj_dist = 2;
    % for a 2xN strip use proj_dist 2:
    [locs,locs_ind]=electrodes2surf(pipe.subjectID, N_localNorm,proj_dist,[1:16],electrodes_all,surface_mask, anat_file, fullfile(pipe.nifti_derivatives,'electrodePositions'));
    
%% 5)Verify electrodes positions on surface 
    % % CTMR Visualization plot projected electrodes:
    th=245; phi=50; 
    figure
    ctmr_surf(cortex,0.9) % generates cortex rendering
    % electrode visualization
    plot_offset = 0.04;  msize = 15;
    label_add_popout(locs,[], plot_offset,msize)
    loc_view(th,phi)
    set(gcf,'color','w')
    fontsize(12,'points')

    %% Save the Brain matrix and electrode locations
    rendering_file_name = fullfile(pipe.dataRoot, pipe.subjectID + "_brain.mat");
    save(rendering_file_name,'cortex','locs')
    pipe.brainStruct =  rendering_file_name;

%% Get back to the working dir
    cd(current_dir)
    clear current_dir
%% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~~~~~~~~~~ DBS localization Pipeline ~~~~~~~~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
% Pipeline to create in-plane DBS visualization
% The pre-processed files are ready for lead localization in LeadDBS
% In addition to leadDBS this script provides pipeline for in-plane visualization 
%% Switch to subject folder for easier searching of files
    current_dir = (pwd);
    cd(pipe.nifti_derivatives);    
%% 0.1.1 Create fused CT-MRI image
    preopMRI = '.../nifti/derivatives/SPMcoreg/preop/anat/sub-XX_ses-preop_acq-XXX_T1w.nii';
    postopCT = '.../nifti/derivatives/SPMcoreg/postop/ct/cores_sub-XX_ses-postop_acq-XXX.nii';
    elecIntensityThresh = 1500;
    pipe = pipe.fuseCTwithMRI(postopCT,preopMRI,elecIntensityThresh);
%% 0.1.2 Use DBS_parse
    fusedImg = '.../nifti/derivatives/fused/preop-MRI_postop-CT_fused.nii';
    pipe = pipe.DBS_parse(fusedImg);

%% 0.1.3 Reslice and Aggregate
    MRI_tmplt = '.../imaging/raw_T1w.nii';
    rideAlong = '.../imaging/raw_T2w.nii';
    pipe = pipe.DBS_reslice_and_aggregate(MRI_tmplt,rideAlong);

%% 0.1.4 in-plane slice preparation 
    aggregate_folder = '.../nifti/derivatives/DBSreslice/aggregates/XX';
    mr_slices = pipe.DBS_prepare_for_plotting(aggregate_folder);
    clear aggregate_folder

%% 0.1.5 Plot the inplane images
    aggregate_file = '.../nifti/derivatives/DBSreslice/aggregates/XX/XX_aggregate_dbs_L.mat';
    depths=0:2.5:7.5;
    inplane_plot = dbs_inplane_sliceplot_sites(aggregate_file, [],depths, 'both');
    clear aggregate_file
%%  Save the images 
    renderDir = fullfile(pipe.dataRoot, 'renderings');
    if ~isfolder(renderDir)
        mkdir(renderDir);
    end
    print(gcf, fullfile(renderDir, pipe.subjectID + "_dbs_inplane.png"), '-dpng', '-r300');
    print(gcf, fullfile(renderDir, pipe.subjectID + "_dbs_inplane.svg"), '-dsvg', '-vector');

    %% Save the in-plane aggregate for activation
    rendering_file_name = fullfile(pipe.dataRoot, pipe.subjectID + "_dbs_inplane.mat");
    save(rendering_file_name,'mr_slices','depths')
 
    %% Plot activation over cor and sag slices
    weights = ones(size(depths))';
    dbs_inplane_sliceplot_activation(mr_slices,depths,weights);

    %% Get back to the working dir
    cd(current_dir)
    clear current_dir

%% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~ Combined ECoG & DBS visualization Pipeline ~~~~~~~~~~~~~~~~~
% ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    
%% 1)  Extract brain structures  from the nii file (repeat for all the segments)
    segment_file = '.../nifti/derivatives/ANTs/Johnson/warped/DBS_labels_desc-warped.nii';
    RANT = nifti_to_surf(4, segment_file);
    PosteriorThalamuls_R = nifti_to_surf(16, segment_file);
    Hypothalamus_R = nifti_to_surf(14, segment_file);
    % Lobus_piriformis_L = nifti_to_surf(11, segment_file);
    % Amygdala_L = nifti_to_surf(9, segment_file);
%% 2) Save the extracted brain structure into the brain file
    varName = 'RANT';
    % Check if the rendering file name exist, if yes, load it's contents, add there a variable to save and save it 
    rendering_file_name = fullfile(pipe.dataRoot, pipe.subjectID + "_brain.mat");
    if isfile(rendering_file_name)
        % Load existing variables into struct
        S = load(rendering_file_name);
    else
        S = struct();
    end
    S.(varName) = RANT;
    % Save fields (NOT the struct itself)
    save(rendering_file_name, '-struct', 'S');

%% 3) Load brain, structures and electrodes
    % Load segmented brain and electrodes
    if ~exist('cortex','var')
        load(pipe.brainStruct);
    end

%% 4) Transform coordinates and trajectories from 'native' into 'raw'
        % Load electrode position reconstruction from lead DBS
    if ~exist('reco','var')
        load('.../LeadLocalization/derivatives/leaddbs/sub-XXX/reconstruction/sub-XXX_desc-reconstruction.mat');
    end

    % Transformation Matrix from LeadDBS 'Native' space into 'Raw' Space
    nativeToRaw_T = '.../LeadLocalization/derivatives/leaddbs/sub-XXX/coregistration/transformations/sub-XXX_from-anchorNative_to-CT_desc-ants.mat';
    % world-space
    coords_native = reco.native.coords_mm{1, 1};
    traj_native = reco.native.trajectory{1, 1};
    DBS_coords = transformLeadDBSNativeToRaw(coords_native, nativeToRaw_T);
    DBS_traj = transformLeadDBSNativeToRaw(traj_native, nativeToRaw_T);

%% 5) Verify Plot brain, electrodes and structures
    th=120; phi=45; 
    plot_offset = 0.03;  msize = 20;

    figure
    hold on;
    % Plot cortex
    ctmr_surf(cortex,0.4);
    % ECoG electrode visualization
    label_add_popout(locs,[], plot_offset,msize)
    
    hold on
        % Add segmented structures
        add_roi_surface(RANT,-4,0.4);
        add_roi_surface(Hypothalamus_R,-2,0.4);
        add_roi_surface(PosteriorThalamuls_R,3,0.4);
    
        hold on
        build_seeg_lead(DBS_coords, 'DBS', 'highcontrast')
        % hold on
        % build_seeg_lead(Temporal_locs, 'DBS', 'highcontrast')
    
        scatter3(DBS_coords(:,1), DBS_coords(:,2), DBS_coords(:,3), 75, 'r', 'filled')
        % scatter3(Temporal_locs(:,1), Temporal_locs(:,2), Temporal_locs(:,3), 75, 'r', 'filled')
        axis equal
    
        % Add legend
        % legend({'Cortex';'ECoG';'Right Thalamus';'Left Thalamus'});
    
        % Plotting stuff
        loc_view(th,phi)
        axis tight
        set(gcf,'color','w')
        fontsize(12,'points')

%% ~~~~~~~~~~~~~~~~~~~~~~~~ SAVE PIPE ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    pipe.savePipe();
