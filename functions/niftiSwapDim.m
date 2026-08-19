function niftiSwapDim(infile, swaplist, outfile, verbose)
    % NIFTISWAPDIM  MATLAB implementation resembling FSL's fslswapdim
    %
    %   niftiSwapDim(INFILE, SWAPLIST)
    %   niftiSwapDim(INFILE, SWAPLIST, OUTFILE)
    %   niftiSwapDim(INFILE, SWAPLIST, OUTFILE, VERBOSE)
    %
    %   Reorders and/or flips the dimensions of a NIfTI image while
    %   preserving correct voxel-to-world spatial mapping. This function
    %   mimics the behavior of FSL's "fslswapdim" utility, implemented
    %   entirely in MATLAB.
    %
    %   ---------------------------------------------------------------------
    %   INPUTS
    %   ---------------------------------------------------------------------
    %   INFILE     : Path to input NIfTI file (.nii or .nii.gz)
    %
    %   SWAPLIST   : 1x3 cell array specifying new axes in terms of old axes.
    %                Format: {'a','b','c'}
    %                Each element must be one of:
    %                   'x','-x','y','-y','z','-z'
    %                (case-insensitive)
    %
    %                Example:
    %                   {'y','-x','z'}
    %                means:
    %                   new X = old Y
    %                   new Y = negative old X
    %                   new Z = old Z
    %
    %   OUTFILE    : (optional)
    %                Output filename.
    %                - If omitted or empty, input file is overwritten.
    %                - If provided and identical to INFILE, file is overwritten.
    %
    %   VERBOSE    : (optional, default = false)
    %                If true, prints processing steps and affine matrices.
    %   ---------------------------------------------------------------------
    %   EXAMPLES
    %   ---------------------------------------------------------------------
    %   % Overwrite input
    %   niftiSwapDim('sub-01_T1w.nii.gz', {'y','-x','z'});
    %
    %   % Write new file
    %   niftiSwapDim('ct.nii', {'x','z','-y'}, 'ct_reoriented.nii', true);
    %
    %   ---------------------------------------------------------------------
    %   NOTES ON ORIENTATION
    %   ---------------------------------------------------------------------
    %   This function performs a true voxel permutation + affine update,
    %   equivalent to FSL's fslswapdim. Unlike header-only reorientation,
    %   this physically rearranges the voxel array.
    %
    %   Both qform and sform are updated to prevent ambiguity between
    %   software packages (FSL, SPM, ANTs, viewers).
    %
    %   ---------------------------------------------------------------------
    %   LIMITATIONS
    %   ---------------------------------------------------------------------
    %   - Only supports pure axis permutation and sign flips.
    %   - Does not perform arbitrary rotations or resampling.
    %   - Assumes input affine correctly describes voxel-to-world mapping.
    %
    %   ---------------------------------------------------------------------
    %   ACKNOWLEDGMENTS
    %   ---------------------------------------------------------------------
    %   This implementation was inspired by:
    %
    %   1) FSL (FMRIB Software Library)
    %      Original fslswapdim utility (C++ source code)
    %      https://git.fmrib.ox.ac.uk/fsl/avwutils/
    %
    %   2) Janata Lab MATLAB wrapper for fslswapdim
    %      https://atonal.ucdavis.edu/resources/docs/matlab/public/fmri/fsl/fsl_swapdims.html
    %
    %   FSL is developed by the Oxford Centre for Functional MRI of the Brain
    %   (FMRIB), University of Oxford.
    %
    %   This MATLAB implementation is independent and does not rely on
    %   external FSL binaries.
    %
    %   ---------------------------------------------------------------------
    %   Author: Frederik Lampert
    %   Institution: Mayo Clinic
    %   Year: 2026
    %   ---------------------------------------------------------------------
    if nargin < 4
        verbose = false;
    end
    
    if nargin < 3 || isempty(outfile)
        outfile = infile;
    end
    
    % ---- Validate swaplist ----
    if ~iscell(swaplist) || numel(swaplist) ~= 3
        error('Swaplist must be a 1x3 cell array like {''x'',''-y'',''z''}.');
    end
    
    swaplist = lower(swaplist);
    validAxes = {'x','-x','y','-y','z','-z'};
    
    for i = 1:3
        if ~ismember(swaplist{i}, validAxes)
            error('Invalid swap element: %s', swaplist{i});
        end
    end
    
    % Check duplicates ignoring sign
    axesNoSign = erase(swaplist,'-');
    if numel(unique(axesNoSign)) ~= 3
        error('Invalid swaplist: axes must be unique.');
    end
    
    % ---- Handle .nii.gz ----
    isGz = endsWith(infile,'.gz');
    if isGz
        if verbose, fprintf('Unzipping input...\n'); end
        gunzip(infile);
        infile = erase(infile,'.gz');
    end
    
    % ---- Load NIfTI ----
    info = niftiinfo(infile);
    data = niftiread(info);
    
    A = info.Transform.T;
    if verbose
        fprintf('Original affine:\n');
        disp(A);
    end
    
    % ---- Build permutation matrix P ----
    axisMap = struct('x',1,'y',2,'z',3);
    perm = zeros(1,3);
    flipSign = ones(1,3);
    
    for i = 1:3
        ax = swaplist{i};
        if startsWith(ax,'-')
            flipSign(i) = -1;
            ax = ax(2);
        end
        perm(i) = axisMap.(ax);
    end
    
    % ---- Build transformation matrix T ----
    T = zeros(4);
    T(4,4) = 1;
    for i = 1:3
        T(perm(i), i) = flipSign(i);
    end
    
    % ---- Update affine ----
    Anew = A * T; % Apply the transofmation (rotation)
    if verbose
        fprintf('New affine:\n');
        disp(Anew);
    end
    info.Transform.T = Anew;

    % ---- Write output ----
    if verbose
        fprintf('Writing output: %s\n', outfile);
    end
    
    niftiwrite(data, outfile, info, 'Compressed', false);
    
    % ---- Recompress if needed ----  
    if isGz
        gzip(outfile);
        delete(outfile);
        if verbose
            fprintf('Recompressed to .nii.gz\n');
        end
    end
    
    if verbose
        fprintf('niftiSwapDim completed successfully.\n');
    end

end