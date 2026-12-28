---@module 'media.util.file_arg'
--- A file name as ffmpeg and ffprobe read it as a file: they take a leading "-" for an option and
--- "word:" for a protocol, so such a relative name is given with "./" in front.

---@param path string
---@return string
return function(path)
  if path:find("^%-") or path:find("^[%w+.,%-][%w+.,%-]+:") then return "./" .. path end
  return path
end
