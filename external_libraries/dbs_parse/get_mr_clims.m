function mr_clims=get_mr_clims(pt,mr_slices)




%%

switch pt
    case 'vspo'
        mr_clims(1).name='fgatir';  mr_clims(1).clims=[0.05 .5]; 
        mr_clims(2).name='T1';      mr_clims(2).clims=[0.1 .4]; 
        mr_clims(3).name='T2';      mr_clims(3).clims=[0.05 .5];
        mr_clims(4).name='fuse';    mr_clims(4).clims=[0.05 .5];
        %
         
    case 'vrte'
        mr_clims(1).name='fgatir';  mr_clims(1).clims=[.1 .7]; 
        mr_clims(2).name='T1';      mr_clims(2).clims=[.1 .8 ]; 
        mr_clims(3).name='T2';      mr_clims(3).clims=[.05 .8];
        mr_clims(4).name='fuse';    mr_clims(4).clims=[0.05 .8];
        %
 end

%% get best color limits to enter above in data preparation 
figure
    for k=1:length(mr_slices.cor_slices(:,1))
        slices_labels{k}=mr_slices.cor_slices(k,1).label;
        clims_labels{k}=mr_clims(k).name;
    end

    %%
    
    for k=1:length(mr_slices.cor_slices(:,1))
        q=find(strcmp(slices_labels{k},clims_labels));
        subplot(2,2,k), kjm_imagesc(mr_slices.cor_slices(k,1).im_slice),title([pt ', ' mr_slices.cor_slices(k).label, ',  ' num2str(mr_clims(q).clims(1)) ' - ' num2str(mr_clims(q).clims(2))]),colormap(gray), colorbar
    end

