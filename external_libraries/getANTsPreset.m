function apref = getANTsPreset(presetName)
% Structured so more presets can be added later with minimal changes.

    switch lower(string(presetName))
        case "precise"
            apref.rigid.gradientstep   = '0.1';
            apref.rigid.metric         = 'MI';
            apref.rigid.metricparams   = '1,32,Regular,0.25';
            apref.rigid.convergence    = '[1000x500x250x100,1e-6,10]';
            apref.rigid.shrinkfactors  = '8x4x2x1';
            apref.rigid.smoothingsigmas = '3x2x1x0vox';

            apref.affine.gradientstep   = '0.1';
            apref.affine.metric         = 'MI';
            apref.affine.metricparams   = '1,32,Regular,0.25';
            apref.affine.convergence    = '[1000x500x250x100,1e-6,10]';
            apref.affine.shrinkfactors  = '8x4x2x1';
            apref.affine.smoothingsigmas = '3x2x1x0vox';

            apref.syn.gradientstep   = '0.1,3,0';
            apref.syn.metric         = 'CC';
            apref.syn.metricparams   = '1,4';
            apref.syn.convergence    = '[100x70x50x20,1e-6,10]';
            apref.syn.shrinkfactors  = '8x4x2x1';
            apref.syn.smoothingsigmas = '3x2x1x0vox';

        otherwise
            error('Unknown ANTs preset: %s', presetName);
    end
end