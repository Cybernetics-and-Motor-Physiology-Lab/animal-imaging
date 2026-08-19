function [atlasCoords, atlasValues] = atlasVolumeToPoints(niftiFile)
    % atlasVolumeToPoints  Convert labeled atlas NIfTI into point cloud in mm space.
    V = spm_vol(niftiFile);
    Y = spm_read_vols(V);
    mask = Y ~= 0;
    [i,j,k] = ind2sub(size(Y), find(mask));
    vox = [i j k ones(numel(i),1)]';
    xyz = V.mat * vox;
    atlasCoords = xyz(1:3,:)';
    atlasValues = Y(mask);
    atlasValues = atlasValues(:);
end