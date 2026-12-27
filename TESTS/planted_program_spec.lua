-- A program this plugin starts is never a file of the current folder: every argv goes through
-- `media.util.start_argv`, which hands it to `lib.nvim.cross.executable.argv` where lib.nvim has that. Fakes only,
-- nothing is started.

---@param H table
return function(H)
  local LIB = "lib.nvim.cross.executable"
  local real = require(LIB)
  local saved = { lib = package.loaded[LIB], system = vim.system, has = vim.fn.has }

  -- a lib.nvim with `argv`: every program gets a folder in front, which shows that the start went through it
  local with_argv = setmetatable({
    argv = function(argv)
      local out = vim.deepcopy(argv)
      out[1] = "X:/of-path/" .. out[1]
      return out
    end,
  }, { __index = real })
  -- a lib.nvim from before `argv`
  local without_argv = setmetatable({}, {
    __index = function(_, key)
      if key ~= "argv" then return real[key] end
    end,
  })

  ---The argv `fn` hands to `vim.system`.
  local function started(fn)
    local seen
    vim.system = function(argv)
      seen = argv
      return {
        pid = 1,
        kill = function() end,
        wait = function()
          return { code = 0, signal = 0, stdout = "", stderr = "" }
        end,
      }
    end
    local ok, err = pcall(fn)
    vim.system = saved.system
    if not ok then error(err, 0) end
    return seen
  end

  local file = vim.fn.tempname() .. ".mp4"
  assert(io.open(file, "w")):close()

  local ok, err = pcall(function()
    local config = require("media.config")
    config.setup({ player = "nvim", bin = { ffprobe = "my-ffprobe", mpv = "my-mpv" } })
    require("media.core.bin").reset()
    vim.fn.has = function(feature)
      if feature == "win32" then return 1 end
      return saved.has(feature)
    end

    for _, case in ipairs({
      { lib = with_argv, prefix = "X:/of-path/" },
      { lib = without_argv, prefix = "" },
    }) do
      package.loaded[LIB] = case.lib
      local function first(name, fn)
        local argv = started(fn)
        H.eq(argv and argv[1], case.prefix .. name, name .. ": the program that is started")
      end
      first("taskkill", function()
        require("media.core.proc").stop({ pid = 4711 })
      end)
      first("nvim", function()
        require("media.core.play").play(file)
      end)
      first("my-ffprobe", function()
        -- a file of its own: a probe of the same path joins the one still in flight
        local asked = vim.fn.tempname() .. ".mp4"
        assert(io.open(asked, "w")):close()
        require("media.core.probe").probe(asked, function() end)
        os.remove(asked)
      end)
      first("my-ffprobe", function()
        local argv = require("media.util.start_argv")({ "my-ffprobe", "-version" })
        vim.system(argv)
      end)
    end

    -- the real lib.nvim, in a folder that brings its own program
    package.loaded[LIB] = saved.lib
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    assert(io.open(dir .. "/planted-tool.exe", "w")):close()
    local cwd = vim.fn.getcwd()
    vim.api.nvim_set_current_dir(dir)
    local argv = require("media.util.start_argv")({ "planted-tool", "x" })
    vim.api.nvim_set_current_dir(cwd)
    vim.fn.delete(dir, "rf")
    if type(real.argv) == "function" and saved.has("win32") == 1 then
      H.ok(argv[1] ~= "planted-tool", "the bare name is not handed on: " .. argv[1])
      H.ok(not argv[1]:find(vim.fs.basename(dir), 1, true), "nor the file of the current folder")
    else
      H.eq(argv[1], "planted-tool", "an older lib.nvim, and another system: unchanged")
    end
    H.eq(argv[2], "x", "the arguments stay")

    -- every place that starts a program takes its argv from the helper
    local helper = debug.getinfo(require("media.util.start_argv"), "S").source:sub(2)
    local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(helper)))
    local bare = {}
    for name, kind in vim.fs.dir(root, { depth = 8 }) do
      -- `start_text` starts the argv its caller got from the helper
      if kind == "file" and name:find("%.lua$") and name ~= "util/start_text.lua" then
        local lines = vim.fn.readfile(root .. "/" .. name)
        for i, line in ipairs(lines) do
          local code = line:gsub("%-%-.*$", "")
          if
            code:find("%.system%(")
            or code:find("vim%.system,")
            or code:find("uv%.spawn%(")
            or code:find("jobstart%(")
          then
            local near = table.concat(lines, "\n", math.max(1, i - 6), math.min(#lines, i + 3))
            if not near:find("start_argv", 1, true) then bare[#bare + 1] = name .. ":" .. i end
          end
        end
      end
    end
    H.eq(table.concat(bare, ", "), "", "starts that do not go through media.util.start_argv")
  end)

  package.loaded[LIB], vim.system, vim.fn.has = saved.lib, saved.system, saved.has
  require("media.config").setup({})
  require("media.core.bin").reset()
  os.remove(file)
  if not ok then error(err, 0) end
end
