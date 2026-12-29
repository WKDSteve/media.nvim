---@diagnostic disable: duplicate-set-field
-- TESTS/play_command_spec.lua -- `:Media play <path>` on Linux, macOS and Windows, by both registrations of the command:
-- what the player and the opener are given for a name with a dash or a colon, for the same name typed with `./`, and
-- for an address. Nothing is started: the platform, the file checks, `vim.system` and the openers are replaced.

---@param H table
return function(H)
  local config = require("media.config")
  local usrcmds = require("media.bindings.usrcmds")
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

  local windows = false
  local there = { ["-take.wav"] = true, ["10:30.mp4"] = true, ["clip.mp4"] = true }
  local seen = {}

  ---What the one program or opener of `:Media play <typed>` was given.
  ---@param typed string
  ---@return string
  local function given(typed)
    seen = {}
    vim.cmd("Media play " .. typed)
    H.eq(#seen, 1, typed .. ": one program")
    return seen[1]
  end

  local ok, err = pcall(function()
    vim.fn.has = function(feature)
      if feature == "win32" then return windows and 1 or 0 end
      if feature == "wsl" or feature == "mac" or feature == "macunix" then return 0 end
      return real.has(feature)
    end
    vim.fn.executable = function()
      return 1
    end
    vim.fn.fnamemodify = function(path, mods)
      if mods == ":p" and not windows then return "/clips/" .. (path:gsub("^%./", "")) end
      return real.fnamemodify(path, mods)
    end
    -- a file of this name in the current folder, however it is written
    local function check(before)
      return function(path, ...)
        local name = path:gsub("^%./", ""):gsub("^/clips/", "")
        if there[name] then return { type = "file" } end
        return before(path, ...)
      end
    end
    vim.uv.fs_lstat, vim.uv.fs_stat = check(real.lstat), check(real.stat)
    vim.system = function(argv)
      seen[#seen + 1] = argv[#argv]
      return { pid = 1 }
    end
    -- what Neovim's own does to a name that is no URI
    vim.ui.open = function(path)
      if not path:match("%w+:") then path = vim.fs.normalize(path) end
      seen[#seen + 1] = path
      return { pid = 1 }
    end

    for _, register in ipairs({ "register", "register_fallback" }) do
      pcall(vim.api.nvim_del_user_command, "Media")
      usrcmds[register]()
      H.eq(vim.fn.exists(":Media"), 2, register .. ": the command is there")

      for _, opener in ipairs({ "lib.nvim", "vim.ui.open" }) do
        local what = register .. ", " .. opener .. ": "
        package.loaded[lib], package.preload[lib] = nil, nil
        if opener == "lib.nvim" then
          package.loaded[lib] = function(path)
            seen[#seen + 1] = path
            return true
          end
        else
          package.preload[lib] = function()
            error("module '" .. lib .. "' not found")
          end
        end

        config.setup({})
        H.eq(given("-take.wav"), "/clips/-take.wav", what .. "a dash")
        H.eq(given("./-take.wav"), "/clips/-take.wav", what .. "a dash, typed with ./")
        H.eq(given("10:30.mp4"), "/clips/10:30.mp4", what .. "a colon")
        H.eq(given("./10:30.mp4"), "/clips/10:30.mp4", what .. "a colon, typed with ./")
        H.eq(given("clip.mp4"), "clip.mp4", what .. "an ordinary name")
        H.eq(given("file:/tmp/a.mp4"), "file:/tmp/a.mp4", what .. "an address")
        H.eq(given("https://host/a.mp4"), "https://host/a.mp4", what .. "a URL")

        config.setup({ player = "nvim" })
        H.eq(given("-take.wav"), "./-take.wav", what .. "the player, a dash")
        H.eq(given("./-take.wav"), "./-take.wav", what .. "the player, typed with ./")
        H.eq(given("10:30.mp4"), "./10:30.mp4", what .. "the player, a colon")
        H.eq(given("file:/tmp/a.mp4"), "file:/tmp/a.mp4", what .. "the player, an address")
      end
    end

    -- Windows, without lib.nvim: the whole path, whatever was typed
    config.setup({})
    windows = true
    for _, typed in ipairs({ "-take.wav", "./-take.wav" }) do
      local got = given(typed)
      H.ok(
        got:find("^%a:\\.*\\%-take%.wav$") or got:find("^\\.*\\%-take%.wav$"),
        "Windows: " .. got
      )
    end
  end)

  vim.fn.has, vim.fn.executable, vim.fn.fnamemodify = real.has, real.executable, real.fnamemodify
  vim.system, vim.ui.open = real.system, real.open
  vim.uv.fs_lstat, vim.uv.fs_stat = real.lstat, real.stat
  package.loaded[lib], package.preload[lib] = real.loaded, real.preload
  vim.env.NVIM_MACHINE_ROLE = real.role
  pcall(vim.api.nvim_del_user_command, "Media")
  config.setup({})
  if not ok then error(err, 0) end
end
