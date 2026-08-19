function dbs_reslice(data)
% function dbsreslice --- 
%     
%     Kai Miller, Mayo Clinic, September 2020, miller.kai@mayo.edu
%
%     This work is licensed under the Creative Commons Attribution 2.0 Generic License. 
%     To view a copy of this license, visit http://creativecommons.org/licenses/by/2.0/ 
%     or send a letter to Creative Commons, PO Box 1866, Mountain View, CA 94042, USA.


%% ac-pc vector
    acmpc=data.AC-data.PC;
    acmpc=acmpc*data.brain_info.mat(1:3,1:3);
    acpc_vec=(acmpc)/(sum((acmpc).^2).^.5);
%     acpc_vec=(data.AC-data.PC)/(sum((data.AC-data.PC).^2).^.5); %unit norm ac-pc vector
    
%% mid-commisural point    
    acpc_mcp=(data.AC+data.PC)/2; % mid-commisural point
    
    for k=1:length(data.ridealong)        
%         RAvox=pos2vox(RAmat,vox2pos(ORmat,ORvox));        
        data.ridealong.mcp=pos2vox(data.ridealong.mat,vox2pos(data.brain_info.mat,acpc_mcp));
    end
    
%% re-center images
    data.brain_info.mat(1:3,4)=-data.brain_info.mat(1:3,1:3)*acpc_mcp.'; % re-center image on mcp
    %
    for k=1:length(data.ridealong)        
        data.ridealong.mat(1:3,4)=-data.ridealong.mat(1:3,1:3)*data.ridealong.mcp.'; % re-center image on mcp
    end    
    
%% plane of midline symmetry
    MLPlanepts=[data.AC; data.PC; data.ML1; data.ML2; data.ML3];
    [pc_vecs,tmp,pc_vals]=pca(MLPlanepts); 
    [tmp,n]=min(abs(pc_vals)); %smallest eigenvalue = normal to plane   
    MLPlane_vec=pc_vecs(:,n).'; % vector defining norm of plane of symmetry (midline plane)
    %     NOTE: need to insert automatic left-right check, and reflect MLPlane vec if pointing to left (because PCA can have "arbitrary" inversions.
    VD_vec=cross(MLPlane_vec,acpc_vec); % ventral-dorsal vector

%%  set up rotation tracker
    dpts=[[MLPlane_vec];...
        [acpc_vec];...
        [VD_vec];...
        [0 0 0]];

%% first need to rotate y-dim into ac-pc vec, which means rotate around Zaxis and Xaxis

    % rotate about z -- (spherical-polar thought) - theta = atan(x/y)
    theta0=atan(acpc_vec(1)/acpc_vec(2));        
    Rz=[...
        [cos(theta0) -sin(theta0) 0];...
        [sin(theta0) cos(theta0) 0];...
        [0 0 1]];    
    a=[Rz*data.brain_info.mat(1:3,1:3)*dpts.'].'; %rotation tracker
    
    % rotate about x -- calculate rotation angle incorporate contraction in acpc projection onto x after rotation about z (factor of 1/theta0)
    phi1=atan(acpc_vec(3)/(acpc_vec(2)/cos(theta0)));  
    Rx=[...
        [1 0 0];...
        [0 cos(phi1) sin(phi1)];...
        [0 -sin(phi1)  cos(phi1)]];    
    b=[Rx*a.'].'; %rotation tracker   

%% then need to rotate x-dim into vector defining norm of plane of symmetry, by rotating about Yaxis
    
    % rotate about y -- y-axis is now coincident with rotated acpc, calculate angle for rotation about y
    eta2=-atan(b(3,1)/b(3,3)); % brute force approach to get angle
    
    Ry=[...
        [cos(eta2) 0 sin(eta2)];...
        [0 1 0];...
        [-sin(eta2) 0  cos(eta2)]];    
       
%% housekeeping
    clear a b n dpts tmp acpc_mcp acpc_vec MLP* VD* pc_* dt_projection 
    clear theta0 phi1 eta2

%% perform rotations and clipping
    rot_mat_acpc=[[Ry*Rx*Rz*data.brain_info.mat(1:3,1:3) Ry*Rx*Rz*data.brain_info.mat(1:3,1:3)*data.brain_info.mat(1:3,4)];[0 0 0 1]]; % matrix for rotation
    [data_acpc] = mri_dbs_rot_clip(data, rot_mat_acpc);
    data_acpc.brain_info.mat(1:3,4)=-data_acpc.MCP.'; % recenter brain around middle commisural point
    
%% package and print acpc data
    data_acpc.brain_info.dim=size(data_acpc.brain_vol);
    data_acpc.brain_info.mat(isnan(data_acpc.brain_info.mat))=1;
    data_acpc.brain_info.dt=data.brain_info.dt;
    tmp=data.brain_info.fname;tmp([-3:0]+end)=[]; data_acpc.brain_info.fname=[tmp '_acpc.nii'];  %delete .nii from end, and add _acpc.nii
    spm_write_vol(data_acpc.brain_info,5000*data_acpc.brain_vol); % need to scale into standard ranges
    

%%

save([data.brain_info.fname(1:(end-4)) '_acpc'],'data_acpc','rot_mat_acpc')
save([data.brain_info.fname(1:(end-4)) '_raw_landmarks'],'data')

       
%% find side
if mean(data_acpc.dbs(:,1)-data_acpc.MCP(1))>0
    Hside='R';
elseif mean(data_acpc.dbs(:,1)-data_acpc.MCP(1))<0
    Hside='L';
else
    error('aaa','dbs not lateralized w.r.t. ac-pc')
end

%% save DBS lead locations separately by side
eval(['DBS_locs_' Hside '=data_acpc.dbs;'])
save([data.brain_info.fname(1:(end-4)) '_DBS_locsACPC_' Hside],['DBS_locs_' Hside])

%% Now Shank rotations and reslicing -- starting from ac-pc coordinates
    % dbs shank axis
    [pc_vecs,dt_projection,pc_vals]=pca(data_acpc.dbs);    
    dbsAxis=pc_vecs(:,find(max(abs(pc_vals)))); % Note: This is in AC-PC space

    % then rotate about X - angle contracted by cos(hz_ang0)
    hx_ang1=-atan(dbsAxis(2)/(dbsAxis(3)));  
    RxH=[...
        [1  0            0];...
        [0  cos(hx_ang1) sin(hx_ang1)];...
        [0 -sin(hx_ang1) cos(hx_ang1)]];   
    
%% Housekeeping
    clear ans dt_projection pc_*
    
%% rotate image and ride-alongs (need to have one function call for all of this and clipping in actual program)
%     rot_mat_dbs=[[RxH*RzH*Ry*Rx*Rz*data.brain_info.mat(1:3,1:3) data.brain_info.mat(1:3,4)];[0 0 0 1]]; % matrix for rotation
    rot_mat_dbs=[[RxH*Ry*Rx*Rz*data.brain_info.mat(1:3,1:3) data.brain_info.mat(1:3,4)];[0 0 0 1]]; % matrix for rotation
    [data_dbs] = mri_dbs_rot_clip(data, rot_mat_dbs);
    data_dbs.brain_info.mat(1:3,4)=-data_dbs.dbs(1,:); % recenter brain in dbstactic coordinates

%% package and print dbscampal data
    data_dbs.brain_info.dt=data.brain_info.dt;
    data_dbs.brain_info.dim=size(data_dbs.brain_vol);
    tmp=data.brain_info.fname;tmp([-3:0]+end)=[]; data_dbs.brain_info.fname=[tmp '_dbs_' Hside '.nii'];  %delete .nii from end, and add _dbs.nii
    spm_write_vol(data_dbs.brain_info,5000*data_dbs.brain_vol); % need to scale into standard ranges
    
%%

save([data.brain_info.fname(1:(end-4)) '_dbs_' Hside],'data_dbs','dbsAxis')



