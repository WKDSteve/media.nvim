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
    spawn = vim.uv.spawn,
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
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.uv.spawn = function(exe, options)
    seen[#seen + 1] = vim.list_extend({ exe, verbatim = options.verbatim }, options.args)
    return {
      unref = function() end,
      close = function() end,
      is_closing = function()
        return false
      end,
    }
  end
  local ok, err = pcall(fn)
  vim.uv.spawn = real.spawn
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
  local role, root = vim.env.NVIM_MACHINE_ROLE, vim.env.SystemRoot
  vim.env.NVIM_MACHINE_ROLE = nil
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
      -- (the test plays Linux on Windows too: Neovim 0.13 spells the path with `/` there, `getcwd()` with `\`)
      H.eq(vim.fs.normalize(seen[1][2]), vim.fs.normalize(path), "linux: the path")
    end
  end

  -- the workstation opens a file with explorer.exe, as lib.nvim.cross.open_default does; a URL does not
  vim.env.SystemRoot = "C:\\Windows"
  for _, value in ipairs({ "workstation", " WorkStation " }) do
    vim.env.NVIM_MACHINE_ROLE = value
    local file = vim.fn.getcwd() .. "/a,b & c.mp4"
    local seen = started("windows", function()
      H.eq(require("media.core.play").play(file), true, value .. ": opened")
    end)
    H.eq(#seen, 1, value .. ": one program")
    H.eq(seen[1][1], "C:\\Windows\\explorer.exe", value .. ": the program, by its full path")
    H.eq(#seen[1], 2, value .. ": the path as one argument")
    H.eq(
      seen[1][2]:sub(1, 1) .. seen[1][2]:sub(-1),
      '""',
      value .. ": quoted, a comma would cut it"
    )
    H.ok(seen[1][2]:find("a,b & c.mp4", 1, true), value .. ": unchanged")
    H.eq(seen[1].verbatim, true, value .. ": nothing adds quotes of its own")
    local url = started("windows", function()
      require("media.core.play").play("https://example.com/a.mp4?x=1&y=2")
    end)
    H.eq(url[1][1], "rundll32.exe", value .. ": a URL still goes to rundll32")
    H.eq(url[1][3], "https://example.com/a.mp4?x=1&y=2", value .. ": the URL untouched")
  end
  for _, value in ipairs({ "laptop", "" }) do
    vim.env.NVIM_MACHINE_ROLE = value
    local seen = started("windows", function()
      require("media.core.play").play(path)
    end)
    H.eq(seen[1][1], "rundll32.exe", "role '" .. value .. "': rundll32")
  end
  vim.env.NVIM_MACHINE_ROLE, vim.env.SystemRoot = role, root
  package.loaded[name], package.preload[name] = real, preload
end
