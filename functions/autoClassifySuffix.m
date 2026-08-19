function suffix = autoClassifySuffix(desc, modality)
    desc = lower(desc);
    if modality == "CT"
        suffix = "CT";
        return
    end

    if contains(desc, {'dwi','dti','diff'})
        suffix = "dwi";

    elseif contains(desc, {'bold','rest','epi'})
        suffix = "bold";

    elseif contains(desc, 'flair')
        suffix = "FLAIR";

    elseif contains(desc, 't2')
        suffix = "T2w";

    elseif contains(desc, {'t1','mprage','bravo','mp2rage'})
        suffix = "T1w";

    else
        suffix = "T1w";
    end

end