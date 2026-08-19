function []=convert_to_slices (pt,side,task,data_dir,image_dir)
% created by kjm
% Modified by FL Mar 2026
%% comment out this section once 'call_convert_to_slices' is fully working

% raw data and imaging aggregate file locations to pull from
data_dir= ['/Volumes/NEUROS/MILLER/SHARED/data_dbs/DBS_patients' filesep pt]; 
image_dir=['/Volumes/NEUROS/MILLER/SHARED/toolbox/dbs_parse/aggregates' filesep pt];
    
%%
    load([image_dir filesep pt '_aggregate_dbs_' side ])
    load([data_dir filesep pt '_' side '_' task])
    
%%
    [mr_slices]=inplane_aggregate_3(pt_info,image_dir);


%%
    if exist('base','var')==1
        for k=1:length(base)
            measure_depths(k,1)=base(k).depth;
        end 
    elseif exist('grip','var')==1
        for k=1:length(grip)
            measure_depths(k,1)=grip(k).depth;
        end 
    elseif exist('raw','var')==1
        for k=1:length(raw)
            measure_depths(k,1)=raw(k).depth;
        end 
    else
        error(['task ' task ' isn''t listed'],['task ' task ' isn''t listed'])
    end
    
    clear k

%% Save ACPC coordinates
    pt_info.AC=data_dbs.AC;
    pt_info.PC=data_dbs.PC;
    pt_info.MCP=data_dbs.MCP;

%% get points that were measured at in ac-pc coordinates for later aggregate use 
    pt_info.measure_pts_micro=get_acpc_coords_v3(data_dbs,pt_info,measure_depths); % micro / tip recordings
    pt_info.measure_pts_macro=get_acpc_coords_v3(data_dbs,pt_info,measure_depths+3); % macro / ring recordings, 3mm higher
    
%% add salient data into pt_info

%     pt_info.measure_pts_micro=measure_pts_micro;
%     pt_info.measure_pts_macro=measure_pts_macro;
    
    % depths of micro on measurement (macro is 3mm higher)
    pt_info.measure_depths=measure_depths;

    % only include relevant task in pt_info structure
    pt_info=rmfield(pt_info,'tasks');
    pt_info.task=task;
    
    % other
    pt_info=rmfield(pt_info,'emgchans');
    

%%    
    clear mr_fgatir mr_T1 mr_T2 ans data_dbs pt side task data_dir image_dir measure_pts measure_depths
    
%%



save(['data' filesep pt_info.name '_' pt_info.task '_' pt_info.side], '-v7.3')

