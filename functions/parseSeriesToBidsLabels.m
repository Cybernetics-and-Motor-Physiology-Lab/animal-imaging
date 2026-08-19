function out = parseSeriesToBidsLabels(seriesDescription, modality, rulesJsonPath)
% modality must be "CT" or "MR"

arguments
    seriesDescription (1,1) string
    modality (1,1) string
    rulesJsonPath (1,1) string = fullfile("json","dicom_bids_rules.json")
end

rules = jsondecode(fileread(rulesJsonPath));

s = seriesDescription;
% s = regexprep(s0, '([a-z])([A-Z])', '$1 $2');  % split CamelCase
% s = lower(s0);
% 
% % Normalize separators
% s = regexprep(s, '[_\-]+', ' ');
% s = regexprep(s, '\s+', ' ');
% s = strtrim(s);

%% ---- Exclusion ----
include = true;
if contains(s,rules.Exclude)
    include = false;
end

% ---- Contrast (ce) ----
ce = "";
if modality == "MR"
    if matchesAnyRegex(s, rules.MR_contrast)
        ce = "gad";
    end
% elseif modality == "CT"
%     if matchesAnyRegex(s, rules.CT_contrast)
%         ce = "gad";
%     end
end

% ---- Plane detection (MR only typically) ----
plane = "";
if modality == "MR"
    plane = detectPlane(s, rules.plane_tokens);
end

% ---- Select keep/drop rules by modality ----
if modality == "CT"
    keepList = rules.CT_keep;
    % dropList = rules.CT_drop;
elseif modality == "MR"
    keepList = rules.MR_keep;
    % dropList = rules.MR_drop;
else
    error("Unknown modality: %s", modality)
end

% ---- Drop unwanted tokens ----
% sClean = applyDrops(s, dropList);

% ---- Extract keep tags ----
tags = extractKeepTags(s, keepList);

% Add plane first (CamelCase later)
if plane ~= ""
    tags = [string(lower(plane)); tags(:)];
end

% ---- Build CamelCase acq ----
% acq = buildCamelCase(tags);

% ---- Build acquisition label (acq first) ----
% remainder = regexprep(sClean, '\s+', '_');
% remainder = regexprep(remainder, '[^A-Za-z0-9_]', '');
% remainder = strip(string(remainder), "_");
acqLabel = strjoin(tags(~ismissing(tags)), "");
% if remainder == ""
%     acqLabel = acq;
% else
%     acqLabel = acq + "_" + remainder;
% end

out = struct( ...
    "seriesDescription", s, ...
    "plane", string(plane), ...
    "ce", string(ce), ...
    "acqLabel", string(acqLabel), ...
    "include", include );
    % "cleaned", string(sClean), ...


end
%% ---------- helpers ----------

function tf = matchesAnyRegex(s, patterns)
tf = false;
for i = 1:numel(patterns)
    if ~isempty(regexp(s, patterns{i}, 'once'))
        tf = true;
        return
    end
end
end

function tags = extractKeepTags(s, keepList)
tags = strings(0,1);
for i = 1:numel(keepList)
    pat = keepList{i};
    m = regexp(s, pat, 'match', 'once');
    if ~isempty(m)
        tags(end+1,1) = m; %normalizeTag(m); %#ok<AGROW>
    end
end
tags = unique(tags, 'stable');
end

function plane = detectPlane(s, planeTokens)
plane = "";
fields = fieldnames(planeTokens);
for i = 1:numel(fields)
    key = fields{i};
    pats = planeTokens.(key);
    for p = 1:numel(pats)
        if ~isempty(regexp(s, pats{p}, 'once'))
            plane = key;
            return
        end
    end
end
end

% function tag = normalizeTag(m)
% % Normalize token to something CamelCase-friendly.
% m = string(m);
% m = lower(m);
% m = regexprep(m, '[^a-z0-9]', '');  % keep alnum only
% tag = m;
% end
% 
% function out = buildCamelCase(tags)
% % tags are lower-case tokens; convert to CamelCase concatenation
% tags = tags(tags ~= "");
% if isempty(tags)
%     out = "Acq";
%     return
% end
% 
% parts = strings(size(tags));
% for i = 1:numel(tags)
%     t = char(tags(i));
%     if isempty(t)
%         parts(i) = "";
%         continue
%     end
%     parts(i) = string([upper(t(1)), t(2:end)]);
% end
% out = join(parts, "");
% out = out{1};
% end
% 
% function sOut = applyDrops(sIn, dropList)
% sOut = sIn;
% for i = 1:numel(dropList)
%     sOut = regexprep(sOut, dropList{i}, ' ');
% end
% sOut = regexprep(sOut, '\s+', ' ');
% sOut = strtrim(sOut);
% end