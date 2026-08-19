function tf = isAbsolutePath(p)
    % Determine whether a path is absolute.
    p = char(p);
    if ispc
        % Windows absolute path (e.g., C:\ or \\server\share)
        tf = ~isempty(regexp(p,'^[A-Za-z]:\\','once')) || startsWith(p,'\\');
    else
        % Unix/macOS absolute path
        tf = startsWith(p,'/');
    end
end