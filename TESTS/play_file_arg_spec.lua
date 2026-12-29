---@diagnostic disable: duplicate-set-field
-- TESTS/play_file_arg_spec.lua -- a file called `-take.wav` or `10:30.mp4` reaches what plays or opens it as a file, not
-- as an option or a protocol. Nothing is started: the platform, `vim.system`, `vim.ui.open` and lib.nvim's opener are
-- replaced, and so are `fs_lstat`, for Windows has no name with a colon, and the current folder, which has one there.

---@param H table
return function(H)
  local config = require("media.config")
  local play = require("media.core.play")
  local lib = "lib.nvim.cross.open_default"
  local real = {
    has = vim.fn.has,
    executable = vim.fn.executable,
    fnamemodify = vim.fn.fnamemodify,
    system = vim.system,
    open = vim.ui.open,
    lstat = vim.uv.fs_lstat,
    stat = vim.uv.fs_stat,
    loaded = package.loaded[lib],
    preload = package.preload[lib],
    role = vim.env.NVIM_MACHINE_ROLE,
  }
  vim.env.NVIM_MACHINE_ROLE = nil

  local flags = { win32 = 0, wsl = 0, mac = 0, macunix = 0 }
  local there = {
    ["10:30.mp4"] = true,
    ["take:1.mp4"] = true,
    ["-take.wav"] = true,
    ["-$NAME.mp4"] = true,
  }
  local seen = {}

  ---The last argument of what was started for `path`, and the program.
  ---@param path string
  ---@return string argument
  ---@return string program
  local function given(path)
    seen = {}
    H.eq(play.play(path), true, path .. ": played")
    H.eq(#seen, 1, path .. ": by one program")
    local argv = seen[1]
    return argv[#argv], (argv[1]:match("[^/\\]*$"))
  end

  ---An opener on Unix gets the whole path: no program reads that as an option or a protocol.
  ---@param path string
  ---@param program string
  local function whole(path, program)
    local got, by = given(path)
    H.eq(got, "/clips/" .. path, program .. ": " .. path)
    H.eq(by, program, path .. ": the opener")
  end

  local ok, err = pcall(function()
    vim.fn.has = function(feature)
      return flags[feature] or real.has(feature)
    end
    vim.fn.executable = function()
      return 1
    end
    vim.fn.fnamemodify = function(path, mods)
      if mods == ":p" and flags.win32 == 0 then return "/clips/" .. (path:gsub("^%./", "")) end
      return real.fnamemodify(path, mods)
    end
    vim.system = function(argv)
      seen[#seen + 1] = argv
      return { pid = 1 }
    end
    local function stat(path)
      local name = path:match("[^/\\]*$")
      return there[name] and { type = "file" } or nil
    end
    vim.uv.fs_lstat, vim.uv.fs_stat = stat, stat
    -- what Neovim's own does to a name that is no URI
    vim.ui.open = function(path)
      if not path:match("%w+:") then path = vim.fs.normalize(path) end
      seen[#seen + 1] = { "ui.open", path }
      return { pid = 1 }
    end

    -- a configured player
    config.setup({ player = "nvim" })
    H.eq(given("-take.wav"), "./-take.wav", "player: a dash")
    H.eq(given("10:30.mp4"), "./10:30.mp4", "player: a colon")
    H.eq(given("take.wav"), "take.wav", "player: an ordinary name")
    H.eq(given("file:/tmp/a.mp4"), "file:/tmp/a.mp4", "player: an address")
    H.eq(given("https://host/a.mp4"), "https://host/a.mp4", "player: a URL")
    flags.win32 = 1
    H.eq(given("-take.wav"), "./-take.wav", "player on Windows: a dash")
    H.eq(given("C:\\clips\\a.mp4"), "C:\\clips\\a.mp4", "player on Windows: a drive")
    flags.win32 = 0
    config.setup({})

    -- lib.nvim's opener
    package.loaded[lib] = function(path)
      seen[#seen + 1] = { "lib", path }
      return true
    end
    whole("-take.wav", "lib")
    whole("take:1.mp4", "lib")
    H.eq(given("take.wav"), "take.wav", "lib: an ordinary name")
    H.eq(given("file:/tmp/a.mp4"), "file:/tmp/a.mp4", "lib: an address")
    flags.win32 = 1
    H.eq(given("-take.wav"), "-take.wav", "lib on Windows: lib.nvim makes it whole")
    flags.win32 = 0

    -- without lib.nvim
    package.loaded[lib] = nil
    package.preload[lib] = function()
      error("module '" .. lib .. "' not found")
    end
    whole("-take.wav", "ui.open")
    whole("take:1.mp4", "ui.open")
    whole("-$NAME.mp4", "xdg-open")
    flags.mac = 1
    whole("-$NAME.mp4", "open")
    flags.mac, flags.win32 = 0, 1
    local got = given("-take.wav")
    H.ok(got:find("\\-take.wav", 1, true), "Windows: the whole path, got " .. got)
    H.ok(not got:find("./", 1, true), "Windows: without ./, got " .. got)
  end)

  vim.fn.has, vim.fn.executable, vim.fn.fnamemodify = real.has, real.executable, real.fnamemodify
  vim.system, vim.ui.open = real.system, real.open
  vim.uv.fs_lstat, vim.uv.fs_stat = real.lstat, real.stat
  package.loaded[lib], package.preload[lib] = real.loaded, real.preload
  vim.env.NVIM_MACHINE_ROLE = real.role
  config.setup({})
  if not ok then error(err, 0) end
end
