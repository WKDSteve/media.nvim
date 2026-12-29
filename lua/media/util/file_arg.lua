---@module 'media.util.file_arg'
--- A file name as ffmpeg and ffprobe have to be given it, so that it stays a file.
---
--- `12:30.mp4` is a protocol called "12" to them, and `-clip.mp4` is an option. Both are ordinary file names on Unix
--- (the second one everywhere); `./` in front says so. An address (`http://…`) and a drive stay as they are.

-- read once: `vim.fn` is not callable from every callback
local WINDOWS = vim.fn.has("win32") == 1

---@param path string
---@param windows? boolean Default: the system Neovim runs on.
---@return string
return function(path, windows)
  if windows == nil then windows = WINDOWS end
  if path:sub(1, 1) == "-" then return "./" .. path end
  if windows and path:match("^%a:") then return path end
  if path:match("^[%w+.-]+://") then return path end
  -- (`subfile,` is the one protocol ffmpeg takes options for in front of the colon)
  if path:match("^[%w+.-]+:") or path:match("^subfile,.*:") then return "./" .. path end
  return path
end
