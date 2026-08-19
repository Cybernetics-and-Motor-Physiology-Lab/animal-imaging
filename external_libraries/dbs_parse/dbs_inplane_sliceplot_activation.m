function dbs_inplane_sliceplot_activation(mr_slices, plot_depths, wts, mr_clims)
            % plotDBSSlices  Plot sagittal and coronal DBS-aligned slices.
            %
            % Inputs
            %   mr_slices    : structure returned by DBS_prepare_for_plotting
            %   plot_depths  : vector of depths to plot (default = -5:5:10)
            %   wts          : num_depths x num_tracks weights matrix (default = zeros)
            %   mr_clims     : struct array with fields .name and .clims
            %
            % Example
            %   obj.plotDBSSlices(mr_slices)
            %   obj.plotDBSSlices(mr_slices, -10:2:10)

            % ---- Validate input ----
            if nargin < 2 || isempty(mr_slices)
                error('mr_slices must be provided.');
            end

            if nargin < 3 || isempty(plot_depths)
                plot_depths = 0:2.5:7.5;
            end

            % ---- Determine number of tracks ----
            if ~isfield(mr_slices, 'cor_slices') || isempty(mr_slices.cor_slices)
                error('mr_slices.cor_slices is missing or empty.');
            end

            corSize = size(mr_slices.cor_slices);
            if numel(corSize) < 2
                num_tracks = 1;
            else
                num_tracks = corSize(2);
            end

            num_depths = numel(plot_depths);

            % ---- Default weights ----
            if nargin < 3 || isempty(wts)
                error('Please assign the activation weights');
            end

            if ~isequal(size(wts), [num_depths, num_tracks])
                error('wts must have size [numel(plot_depths) x num_tracks].');
            end


            %% ---- Default MRI contrast limits ----
            if nargin < 4 || isempty(mr_clims)
                clims = [0.05 0.95];
            end

            %% ---- Plot individual tracks ----
            for track_nums = 1:num_tracks
                mr_clims.name  = mr_slices.cor_slices(track_nums).label;     mr_clims.clims = clims;
                % % zoomed out
                % sag_sliceplot_rb(mr_slices, plot_depths, wts(:,track_nums), 'n', mr_clims, track_nums);
                % cor_sliceplot_rb(mr_slices, plot_depths, wts(:,track_nums), 'n', mr_clims, track_nums);
                % zoomed in
                sag_sliceplot_rb(mr_slices, plot_depths, wts(:,track_nums), 'n', mr_clims, track_nums);
                cor_sliceplot_rb(mr_slices, plot_depths, wts(:,track_nums), 'n', mr_clims, track_nums);
            end
            fprintf('DBS slice plotting complete.\n');
        end