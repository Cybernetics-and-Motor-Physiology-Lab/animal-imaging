%Plotting in-plane DBS MRI images
%load result file of 'convert to slices'
%change clims and weights if needed
% run

addpath 'dbs_parse'


%% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  Default if there is no MR CLIMS

    if exist('mr_clims','var')~=1
        % mr_clims(1).name='fgatir';  mr_clims(1).clims=[.0 .4];
        mr_clims(1).name='fgatir';  mr_clims(1).clims=[.0 .4]; 
        % mr_clims(2).name='T1';      mr_clims(2).clims=[.1 .5 ];
        mr_clims(2).name='T1';      mr_clims(2).clims=[.05 .8]; 
        mr_clims(3).name='T2';      mr_clims(3).clims=[.05 .8];
        mr_clims(4).name='fuse';    mr_clims(4).clims=[.05 .8];
    end

%% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  Housekeeping

    % define a few things to start
    num_tracks=length(pt_info.tracks); % number of tracks
    % plot_depths=pt_info.measure_depths+3; % NOTE: you will want to add 3 to this if you are using the macro electrode recording
    plot_depths=pt_info.measure_depths; % This is for micro 

    num_depths=length(plot_depths);
    
%% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  Create plot weights variable from your analyses

        % weights is indexed as wts(depth_index,track_index)
        for k=1:num_depths % depths
            for q=1:num_tracks % tracks        
                % wts(k,q)=rand-.5; % FIX HERE WITH THE WEIGHTS OF WHAT YOU WOULD ACTUALLY LIKE TO PLOT
                wts(k,q)=1;
            end, clear q
        end, clear k

        % wts=([4.2;5.325;4.1;5.0;5.3;5.325;4.9;4.7;4.5;4.3;4.9;4.6;4.6;5.1;4.6;4.6;5.4;6.1;6.2;6.2;6.4;6.4;6.8;5.325;6.7;6.1;6.1;5.325]);%gggm_alpha_wts
        % patientinfo.measure_depths has .001 at end instead of in depth
        % order so switched .001 wt to last
        % wts=([3.4;4.0375;3.2;4.0;3.9;4.0375;3.7;3.7;3.5;3.2;3.4;3.2;3.0;3.4;3.3;3.4;3.5;4.5;5.2;5.0;4.7;5.3;5.7;4.0375;5.7;4.7;4.3;4.0375]);%gggm_beta_wts
        % wts=zscore(wts);

        % wts=[-0.23;-0.17];
    
%% %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%  Plot sagittal and coronal slices for wts


        % note that 'n' and 'y' denote automated zooming in on image (can also do this by hand and axes are linked)    
        % plot individual tracks with and without zooming in

        % individual tracks
        for track_nums=1:num_tracks
            % zoomed out
            sag_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'n',mr_clims,track_nums)        
            cor_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'n',mr_clims,track_nums)

            % zoomed in
            sag_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'y',mr_clims,track_nums)
%             kjm_printfig(['figs' filesep pt filesep pt '_' ptside '_sag_' 'FEATURENAMEHERE' '_track_' num2str(track_nums)],[20 20]) % name of file and paper dimensions of figure - 

            cor_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'y',mr_clims,track_nums)        
%             kjm_printfig(['figs' filesep pt filesep pt '_' ptside '_cor_'  'FEATURENAMEHERE' '_track_' num2str(track_nums)],[20 20]) % name of file and paper dimensions of figure - 
        end

        % multitrack    
        if num_tracks>1
            track_nums=1:num_tracks;

            % multiple tracks - sagittal plot
            sag_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'n',mr_clims,track_nums)
            sag_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'y',mr_clims,track_nums)
%             kjm_printfig(['figs' filesep pt filesep pt '_' ptside '_sag_' 'FEATURENAMEHERE' '_all_tracks'],[20 20]) % name of file and paper dimensions of figure - 

            % multiple tracks - coronal plot
            cor_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'n',mr_clims,track_nums)
            cor_sliceplot_rb(mr_slices,plot_depths,wts(:,track_nums),'y',mr_clims,track_nums)
%             kjm_printfig(['figs' filesep pt filesep pt '_' ptside '_cor_' 'FEATURENAMEHERE' '_all_tracks'],[20 20]) % name of file and paper dimensions of figure - 
        end
