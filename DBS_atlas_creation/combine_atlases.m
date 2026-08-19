clear all; close all; clc;

%% ---------- Specify paths --------------
main_template = '.../Jhonson_canine_population_template.nii';
moved_template = '.../Czeibert_Brain_template.nii';
moved_labels = '.../Czeibert_Brain_label.nii';

%%  --------- Align the data --------------
% Load header of the main brain template
[~, main_hdr] = readVol(main_template);
% Extract the translation shift from the matrix
shift = main_hdr.mat(1:3, 4);

% Load the moved brain template
[moved_tmpl_data, moved_tmpl_hdr] = readVol(moved_template);
% Load the moved brain template labels
[moved_lbls_data, moved_lbls_hdr] = readVol(moved_labels);

% Apply shift 
moved_tmpl_hdr.mat(1:3, 4) = shift;
moved_lbls_hdr.mat(1:3, 4) = shift;

% Save shifted (moved) data
% writeVol(strrep(moved_template, '.nii', '_moved.nii'), moved_tmpl_data, moved_tmpl_hdr.mat);
% writeVol(strrep(moved_labels, '.nii', '_moved.nii'), moved_lbls_data, moved_lbls_hdr.mat);
% ^ Set origin to the same voxel position as in the original image using SPM


%% ----- NONLINEAR CORREGISTRATION USING ANTS ------
% Instructions for registration: https://github.com/ANTsX/ANTs/wiki/Forward-and-inverse-warps-for-warping-images,-pointsets-and-Jacobians
%
% Open Terminal and paste following commands:
% 1) Register secondary atlas template to main Template
%
% antsRegistrationSyN.sh \
% 	-d 3 \
% 	-f /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/Jhonson_canine_population_template.nii \
% 	-m /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/Czeibert_Brain_template_moved.nii \
% 	-o /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/CzeibertToJhonson \
% 	-i Identity
% 
% 2) Convert Atlas Labels to Main Template space (using warp)
% 
% antsApplyTransforms \
% 	-d 3 \
% 	-i /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/Czeibert_Brain_label_moved.nii \
% 	-r /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/Jhonson_canine_population_template.nii \% 	-t /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/CzeibertToJhonson1Warp.nii.gz \
% 	-t /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/CzeibertToJhonson0GenericAffine.mat \
% 	-o /Users/lampert.frederik/Documents/Mayo/CorTec/data/canine_atlases/Custom_combined_Czeibert_Johnson/warped_CzeibertToJhonson_labels.nii.gz \
% 	-n NearestNeighbor

%% Load label-maps
tree = xml2struct('.../Canine-labels-update.xml');
refTable = readtable('.../CanineAtlas_reference_table_update.csv', 'FileType', 'text', 'Delimiter', ',');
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

% Save the update roiStruct
save('.../roiStruct.mat', 'roiStruct');

