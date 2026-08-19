function DBSResliceTracker(~, ~, origCallback, workDir)
    % Count existing DBS files
    dbsFiles = dir(fullfile(workDir, '*_dbs_*.nii'));
    nLeads = numel(dbsFiles);

    if nLeads == 0
        warndlg('No DBS leads detected. Please mark at least one lead.');
        return
    end

    % Ask user
    choice = questdlg(sprintf('Detected %d lead(s). Continue with reslice?', nLeads), ...
        'DBS Check', 'Yes','No','No');

    if strcmp(choice,'Yes')

        % Execute original callback
        try
            if isa(origCallback,'function_handle')
                origCallback();
            else
                eval(origCallback);
            end
        catch ME
            warning(ME.identifier,'Error executing original DBS reslice callback:\n%s', ME.message);
        end

    else
        fprintf('Please mark additional DBS lead(s) before reslicing.\n');
    end

end