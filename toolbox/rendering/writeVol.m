%   Write a nifti file  (using spm write)
%   V = writeVolume(filename, data, varargin)
%
%   filename    = the filepath to which the nifti should be written
%   data        = the 3d volume data to write to the nifti
%   affineInput = the affine matrix to use in the header of the new nifti file, this can be either:
%                 1. a 4x4 affine matrix
%                 2. a filepath to a nifti, which's affine matrix will be used
%                 3. empty, where a matrix will be made up (not recommended)
%
%   Returns: 
%       V       = A reference to the newly created volume
% 
%   Copyright (C) 2016 Max van den Boom
%
function V = writeVol(filename, data, affineInput)
 
    % check if the image file does not exists
    if exist(filename, 'file') ~= 0
        fprintf(2, ['Warning: output image (', filename, ') already exists\n']);
        
        button = questdlg('Image already exists, overwrite?', 'Overwrite?', 'yes', 'no', 'no');
        
        if ~strcmp(button, 'yes')
            return;
        end
        
        % remove file
        delete(filename);
        
    end

    % retrieve the image size
    dims = size(data);
    
    if length(dims) ~= 3
       % invalid number of dimensions in data
       
        fprintf(2, ['Error: invalid number of dimensions in data\n']);
        return;
        
    end
    
    new_vol = struct();
    
    new_vol.fname = filename;
    new_vol.dim = dims;
    new_vol.dt = [spm_type('float32') 0]; % little endian (0)
    
    % variable to hold the input matrix (if one is given)
    inputMatrix = [];
    
    % check if a valid header parameter was given and retrieve the matrix
    if ~isempty(affineInput)
        dims = size(affineInput);
        
        if length(dims) ~= 2 then

           % give error and return
           fprintf(2, ['Error: invalid input/format for header\n']);
           return;
           
        end
        
        % check if it is a filename or a matrix
        if dims(1) == 4 && dims(2) == 4
            % matrix
            
            % use the matrix given as input
            inputMatrix = affineInput;
            
        elseif dims(1) == 1 && dims(2) > 2
            % file
            
            % check if the header input exists
            if exist(affineInput, 'file') == 0
                fprintf(2, ['Warning: header input image (', affineInput, ') does not exists\n']);
                return;
            end

            % read the volume and use it's matrix as input
            volume = spm_vol(affineInput);
            inputMatrix = volume.mat;

        else
            
            % give error and return
            fprintf(2, ['Error: invalid input/format for header\n']);
            return;
            
        end
        
    end
            
            
    % check if there is header input and whether it is a filename of a matrix
    if isempty(inputMatrix)
        
        fprintf(2, ['Warning: using standard header from function\n']);
        
        %{
        new_vol.mat = [-2     0     0    92
                        0     2     0  -128
                        0     0     2   -74
                        0     0     0     1 ];
        %}
        %{
        new_vol.mat = [-2.1904  -0.0098   0.0032  121.3716;
                       -0.0098  -2.1905  -0.0017  124.8064;
                        0.0032   0.0017   2.2000    6.6184;
                        0        0        0         1      ];
        %}
        %{
        new_vol.mat = [-2     0     0    80
                        0     2     0  -114
                        0     0     2   -52
                        0     0     0     1 ];
        %}
        
        new_vol.mat = [-1.50000000000000,0,-7.24035226809054e-17,91.5000000000000;
                        1.25946467127765e-16,1.50000000000000,4.34421149320322e-16,-127.500000000000;
                       -4.08915054984585e-16,-2.18809772864577e-16,1.50000000000000,-73.5000000000000;
                        0,0,0,1];
       
    else
        
        new_vol.mat = inputMatrix;

    end
    
    % set pinfo
    %new_vol.pinfo = [1 0 0]';
    %new_vol = rmfield(new_vol, 'pinfo');
    %new_vol.pinfo = [];
    
    % create the volume
    V = spm_create_vol(new_vol);
    
    % write the data to the volume
    spm_write_vol(V, data);
    
end