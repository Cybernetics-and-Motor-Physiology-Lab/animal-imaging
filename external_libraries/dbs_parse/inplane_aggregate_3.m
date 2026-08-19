function [mr_slices]=inplane_aggregate_3(pt_info)

%% extract variables from pt_info
% will have to come back and fix this later for offsets
    subject=pt_info.name; 
    dbs_side=pt_info.side;

    x_offset=pt_info.implantoffset(1);
    y_offset=pt_info.implantoffset(2);
    z_offset=pt_info.implantdepth;

%% load MRIs
agg_path='BRYAN - MAKE THIS POINT TO YOUR DBS PARSE ... /dbs_parse/aggregates';

    load([agg_path filesep subject filesep subject '_aggregate_dbs_' dbs_side '.mat'])  

%% get everything into usable form    
    % Volumes resliced along DBS lead, dimensions X, Y, Z -- V should be aligned with isotropic voxels    
    bmat=data_dbs.brain_info.mat;
    bvol=data_dbs.brain_vol;
    dbs=vox2pos(data_dbs.brain_info.mat,data_dbs.dbs);
    clear data_dbs

    % x, y, and z -- each is the spatial index in AC-PC into the corresponding aspect of the matrix V
    
    % x: vector of x-values in mm corresponding to the first dimension of V (left-->right)
    x=[1:size(bvol,1)].'*bmat(1,1)+bmat(1,4);

    % y: vector of y-values in mm corresponding to the second dimension of V (posterior-->anterior)
    y=[1:size(bvol,2)].'*bmat(2,2)+bmat(2,4);

    % z: vector of z-values in mm corresponding to the third dimension of V (inferior-->superior)
    z=[1:size(bvol,3)].'*bmat(3,3)+bmat(3,4);

%% fused volume is the volume from within data_dbs structure
    mr_fuse=bvol;    

%% need dbs angles
    dbs=vox2pos(bmat,dbs); % points clicked on dbs lead
    [pc_vecs,tmp,pc_vals]=pca(dbs); % pca of dbs shank points    
    dbsAxis=pc_vecs(:,find(max(abs(pc_vals)))); % dbs shank axis

    % then rotate about  - angle contracted by cos(hz_ang0)
    dbs_ang_cor=atan(dbsAxis(1)/(dbsAxis(3)));
    
    
    dbs_ang_sag=atan(dbsAxis(2)/(dbsAxis(3)));
    
%% get slices
    mrtypes=who('mr_*');
           
    for q=1:length(pt_info.tracks)
            switch pt_info.tracks{q}
                
                
 %('center' 'ant' 'post' 'med' 'lat' 'antmed' 'antlat' 'postmed' 'postlat')

                
                
                case 'center', x_trackoffset(q)=0; y_trackoffset(q)=0; 
                case 'ant', x_trackoffset(q)=0; y_trackoffset(q)=2; 
                case 'post', x_trackoffset(q)=0; y_trackoffset(q)=-2; 
                case 'left', x_trackoffset(q)=-2; y_trackoffset(q)=0; 
                case 'right', x_trackoffset(q)=2; y_trackoffset(q)=0; 
                case 'anterior-right', x_trackoffset(q)=1.414; y_trackoffset(q)=1.414; 
                case 'posterior-right', x_trackoffset(q)=1.414; y_trackoffset(q)=-1.414; 
                case 'anterior-left', x_trackoffset(q)=-1.414; y_trackoffset(q)=1.414; 
                case 'posterior-left', x_trackoffset(q)=-1.414; y_trackoffset(q)=-1.414; 
            end % switch
        for k=1:length(mrtypes) 
            cor_slices(k,q).im_slice=eval(['squeeze(' mrtypes{k} '(:,' num2str(floor(abs(bmat(2,4)/bmat(2,2)))+round(y_trackoffset(q)-y_offset)) ',:))']);    
            sag_slices(k,q).im_slice=eval(['squeeze(' mrtypes{k} '(' num2str(floor(abs(bmat(1,4)/bmat(1,1)))+round(x_trackoffset(q)-x_offset)) ',:,:))']);  
            cor_slices(k,q).im_slice=cor_slices(k,q).im_slice/(max(max(cor_slices(k,q).im_slice)));
            c(k,q).im_slice=sag_slices(k,q).im_slice/(max(max(sag_slices(k,q).im_slice)));
            
            
            % labels of MRI
            cor_slices(k,q).label=mrtypes{k}(4:end);
            sag_slices(k,q).label=mrtypes{k}(4:end);
            % track offsets
            cor_slices(k,q).x_trackoffset=x_trackoffset;
            cor_slices(k,q).y_trackoffset=y_trackoffset;           
        end, clear k
        

    end, clear q

%% wrap in structure for export    
    mr_slices.cor_slices=cor_slices;
    mr_slices.sag_slices=sag_slices;
    mr_slices.dbs_ang_cor=dbs_ang_cor;
    mr_slices.dbs_ang_sag=dbs_ang_sag;
%     mr_slices.slice_labels=slice_labels;
    mr_slices.x=x;
    mr_slices.y=y;
    mr_slices.z=z;
    
    mr_slices.x_offset=x_offset;
    mr_slices.y_offset=y_offset;
    mr_slices.z_offset=z_offset;
    
    mr_slices.x_trackoffset=x_trackoffset;
    mr_slices.y_trackoffset=y_trackoffset;      
    
%%
%     clear dbs pc* mr* bvol bmat k tmp dbsAxis m

