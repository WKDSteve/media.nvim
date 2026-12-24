---@module 'media.util.write'
---@brief Write a text file so that a failure leaves the old one alone.
---@description
--- The texts written next to a file are meant to be corrected by hand. Opening one with `"w"` empties it
--- before the first new byte is written, so a full disk would cost the reader their corrections.

local M = {}

local uv = vim.uv or vim.loop

---@param path string
---@param content string
---@return boolean ok
---@return string|nil err
local function put(path, content)
  local fd, err = io.open(path, "w")
  if not fd then return false, err or ("could not open " .. path) end
  local wok, werr = fd:write(content)
  local cok, cerr = fd:close()
  if not wok then return false, werr or ("could not write " .. path) end
  if not cok then return false, cerr or ("could not close " .. path) end
  return true, nil
end

--- Write `content` to `path`: to a file beside it first, which then takes its place. A link stays a link,
--- and an existing file keeps its permissions.
---@param path string
---@param content string
---@return boolean ok
---@return string|nil err
function M.write(path, content)
  local target = uv.fs_realpath(path) or path
  local old = uv.fs_stat(target)
  -- A pipe or a device has no old text to keep, and must not be replaced by a file.
  if old and old.type ~= "file" then return put(target, content) end
  if old then
    -- Renaming over a write-protected file would work, and must not.
    if not uv.fs_access(target, "W") then return false, target .. ": permission denied" end
    -- No file can be made beside it: the direct way is the only one. So it is for a file with a second name
    -- (a hard link), which a rename would leave with the old text.
    if not uv.fs_access(vim.fs.dirname(target), "W") or (old.nlink or 1) > 1 then
      return put(target, content)
    end
  end

  -- A name of its own rather than `target` with a suffix, which could get longer than a name may be.
  local tmp = ("%s/.media-nvim-%d.tmp"):format(vim.fs.dirname(target), uv.os_getpid())
  local ok, err = put(tmp, content)
  if not ok then
    uv.fs_unlink(tmp)
    return false, err
  end
  if old then uv.fs_chmod(tmp, old.mode % 4096) end
  if uv.fs_rename(tmp, target) then return true, nil end
  -- Windows refuses to replace a file some program has open, which can still be written. The disk just took
  -- the whole text, so the direct way is a small risk here.
  ok, err = put(target, content)
  uv.fs_unlink(tmp)
  return ok, err
end

return M
