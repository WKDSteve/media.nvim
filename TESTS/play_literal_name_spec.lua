---@diagnostic disable: duplicate-set-field
-- TESTS/play_literal_name_spec.lua -- without lib.nvim, a file that is there under a name with `$NAME` in it is
-- opened under that name: `vim.ui.open` would expand it. Nothing is started and no server is asked: `vim.ui.open`,
-- `vim.system` and, for the UNC path, `fs_stat` are replaced.

---@param H table
return function(H)
  require("media.config").setup({})
  local name = "lib.nvim.cross.open_default"
  local real_loaded, real_preload = package.loaded[name], package.preload[name]
  package.loaded[name] = nil
  package.preload[name] = function()
    error("module '" .. name .. "' not found")
  end

  local real = {
    has = vim.fn.has,
    executable = vim.fn.executable,
    fnamemodify = vim.fn.fnamemodify,
    system = vim.system,
    open = vim.ui.open,
    stat = vim.uv.fs_stat,
    cwd = vim.fn.getcwd(),
    role = vim.env.NVIM_MACHINE_ROLE,
  }
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.env.NVIM_MACHINE_ROLE = nil
  vim.env.MEDIA_SPEC_PLAY = "elsewhere"

  local win32 = false
  local started = {}
  vim.fn.has = function(feature)
    if feature == "win32" then return win32 and 1 or 0 end
    if feature == "wsl" or feature == "mac" or feature == "macunix" then return 0 end
    return real.has(feature)
  end
  vim.fn.executable = function()
    return 1
  end
  vim.system = function(argv)
    started[#started + 1] = argv
    return { pid = 1 }
  end
  -- what Neovim's own does to a name that is no URI
  vim.ui.open = function(path)
    if not path:match("%w+:") then path = vim.fs.normalize(path) end
    started[#started + 1] = { "ui.open", path }
    return { pid = 1 }
  end

  -- the program that is started, whatever folder of $PATH it is named in (`media.util.start_argv`)
  local function program(argv)
    return (argv[1]:match("[^/\\]*$"))
  end

  local ok, err = pcall(function()
    local play = require("media.core.play")
    local function opened(path)
      started = {}
      H.eq(play.play(path), true, path)
      H.eq(#started, 1, path .. ": one program")
      return started[1]
    end

    assert(vim.uv.chdir(dir))
    local file = "$MEDIA_SPEC_PLAY.mp4"
    assert(io.open(file, "w")):close()
    local argv = opened(file)
    H.eq(program(argv), "xdg-open", "the opener")
    H.eq(argv[2], file, "the file of this name")
    argv = opened("$MEDIA_SPEC_PLAY.none.mp4")
    H.eq(argv[1], "ui.open", "no such file: as before")
    argv = opened("https://example.com/$MEDIA_SPEC_PLAY.mp4")
    H.eq(argv[2], "https://example.com/$MEDIA_SPEC_PLAY.mp4", "a URL")

    -- a UNC path has no drive letter, so `vim.ui.open` takes it for a name to expand
    win32 = true
    local unc = "\\\\server\\share\\$MEDIA_SPEC_PLAY.mp4"
    vim.fn.fnamemodify = function(path, mods)
      if path == unc then return path end
      return real.fnamemodify(path, mods)
    end
    vim.uv.fs_stat = function(path)
      if path == unc then return { type = "file" } end
      return real.stat(path)
    end
    argv = opened(unc)
    H.eq(program(argv), "rundll32.exe", "UNC: the program")
    H.eq(argv[3], unc, "UNC: the path unchanged")
  end)

  vim.fn.has, vim.fn.executable, vim.fn.fnamemodify = real.has, real.executable, real.fnamemodify
  vim.system, vim.ui.open, vim.uv.fs_stat = real.system, real.open, real.stat
  vim.env.NVIM_MACHINE_ROLE, vim.env.MEDIA_SPEC_PLAY = real.role, nil
  package.loaded[name], package.preload[name] = real_loaded, real_preload
  vim.api.nvim_set_current_dir(real.cwd)
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
