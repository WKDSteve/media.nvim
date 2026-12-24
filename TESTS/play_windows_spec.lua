---@diagnostic disable: duplicate-set-field, need-check-nil
-- TESTS/play_windows_spec.lua -- on Windows and WSL the path of a media file
-- goes to a program as one argument, never through one that reads it as command text (cmd.exe, wslview). Nothing is
-- started: the platform, `vim.system` and `jobstart` are replaced.

---Run `fn` as on `os_name` ("windows"|"wsl"|"linux") and return the argv of what it started.
---@param os_name string
---@param fn fun()
---@return string[][]
local function started(os_name, fn)
  local seen = {}
  local real = {
    has = vim.fn.has,
    executable = vim.fn.executable,
    jobstart = vim.fn.jobstart,
    system = vim.system,
  }
  local names, saved = { "is_windows", "is_wsl", "is_macos" }, {}
  for _, name in ipairs(names) do
    saved[name] = package.loaded["lib.nvim.cross.platform." .. name]
    package.loaded["lib.nvim.cross.platform." .. name] = function()
      return name == "is_" .. os_name
    end
  end
  local flags =
    { win32 = os_name == "windows", wsl = os_name == "wsl", mac = false, macunix = false }
  vim.fn.has = function(feature)
    if flags[feature] ~= nil then return flags[feature] and 1 or 0 end
    return real.has(feature)
  end
  vim.fn.executable = function()
    return 1
  end
  vim.fn.jobstart = function(argv)
    seen[#seen + 1] = argv
    return 1
  end
  vim.system = function(argv)
    seen[#seen + 1] = argv
    return { pid = 1 }
  end
  local ok, err = pcall(fn)
  vim.fn.has, vim.fn.executable, vim.fn.jobstart, vim.system =
    real.has, real.executable, real.jobstart, real.system
  for _, name in ipairs(names) do
    package.loaded["lib.nvim.cross.platform." .. name] = saved[name]
  end
  if not ok then error(err, 0) end
  return seen
end

return function(H)
  require("media.config").setup({})
  local name = "lib.nvim.cross.open_default"
  local real, preload = package.loaded[name], package.preload[name]
  package.loaded[name] = nil
  package.preload[name] = function()
    error("module '" .. name .. "' not found")
  end
  local path = vim.fn.getcwd() .. "/a&b.mp4"
  for _, os_name in ipairs({ "windows", "linux" }) do
    local seen = started(os_name, function()
      H.eq(require("media.core.play").play(path), true, os_name .. ": opened")
    end)
    H.eq(#seen, 1, os_name .. ": one program")
    if os_name == "windows" then
      H.eq(seen[1][1], "rundll32.exe", "windows: the program")
      H.eq(#seen[1], 3, "windows: the path as one argument")
      H.ok(seen[1][3]:find("a&b.mp4", 1, true), "windows: unchanged")
    else
      H.eq(seen[1][1], "xdg-open", "linux: as before")
      H.eq(seen[1][2], path, "linux: the path")
    end
  end
  package.loaded[name], package.preload[name] = real, preload
end
