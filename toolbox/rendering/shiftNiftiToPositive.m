function shiftNiftiToPositive()
% Shift all intensities in a NIfTI CT to be nonnegative and save as a new file.
% - Lets you choose input and output via GUI dialogs.
% - Preserves geometry; records the applied offset in the header Description.

    %=== Pick input ===
    [inFile, inPath] = uigetfile({'*.nii;*.nii.gz','NIfTI files (*.nii, *.nii.gz)'}, ...
                                 'Select CT NIfTI');
    if isequal(inFile,0); disp('Canceled.'); return; end
    inFull = fullfile(inPath,inFile);

    %=== Read ===
    info = niftiinfo(inFull);
    I = double(niftiread(info));

    %=== Compute and apply shift ===
    offset = -min(I(:));            % e.g., 1033 if min is -1033
    Ishift = I + offset;            % now min(Ishift) = 0

    %=== Choose an efficient data type (uint16 if it fits, else single) ===
    % if max(Ishift(:)) <= 65535
    %     outData = uint16(Ishift);
    %     info.Datatype = 'uint16';
    % else
        outData = single(Ishift);
        info.Datatype = 'single';
    % end

    %=== Annotate header ===
    stamp = sprintf('Shifted by +%g to make intensities nonnegative (original min %.3g).', ...
                     offset, min(I(:)));
    info.Description = stamp;


    %=== Pick output ===
    [~, base, ~] = fileparts(inFile);
    % handle ".nii.gz" double extension
    if endsWith(inFile,'.nii.gz','IgnoreCase',true)
        base = erase(base,'.nii');  % fileparts leaves ".nii" in base for .nii.gz
    end
    outFile = base + "_IntensityShifted.nii";  % default to compressed NIfTI

    % [outFile, outPath] = uiputfile({'*.nii;*.nii.gz','NIfTI files (*.nii, *.nii.gz)'}, ...
    %                                'Save shifted volume as...', defName);

    outFull = fullfile(inPath,outFile);

    %=== Write (compressed if extension ends with .nii.gz) ===
    doCompress = endsWith(outFull,'.nii.gz','IgnoreCase',true);
    niftiwrite(outData, outFull, info, 'Compressed', doCompress);

    fprintf('Done. Wrote: %s\nApplied offset: +%g\nNew range: [%g, %g]\n', ...
            outFull, offset, double(min(outData(:))), double(max(outData(:))));
end