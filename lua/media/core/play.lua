---@module 'media.core.play'
---@brief Hand a file to something that can actually play it.
---@description
--- This plugin renders stills; it does not play anything, and inside a terminal
--- Neovim nothing can. The correct end of the feature is therefore a handoff,
--- and it is worth having here rather than in every consumer because two of the
--- three things it has to get right are not obvious.
---
--- **`detach` is not used, and must not be.** On Windows,
--- `jobstart(argv, { detach = true })` never runs a *console* program at all:
--- libuv's `DETACHED_PROCESS` leaves the child without standard handles, and an
--- interpreter exits before its first statement — while `jobstart` still
--- returns a valid job id, so it looks like success. `require("media.util.start_text").system(argv, {})`
--- without waiting is the form that works for both console and GUI players.
---
--- **The player's window will open behind the terminal, and that is not a bug
--- here.** Windows grants `SetForegroundWindow` only to the process that owns
--- the foreground window; inside a terminal that is the terminal host, not
--- `nvim.exe`, so a window spawned from here is created behind everything.
--- Raising it needs the `AttachThreadInput` dance against a window handle this
--- module does not have and should not go looking for. Under a GUI Neovim the
--- same code puts the player in front, which is what makes the difference look
--- intermittent rather than structural — it is worth knowing before filing it
--- as a defect.
---
--- **No configured player is the good default.** The system handler is a choice
--- the user already made once, in their desktop environment, and it is right
--- more often than any guess this plugin could make.

local M = {}

--- The configured player as an argv prefix, or nil when none is configured or
--- the configured one cannot be found.
---@return string[]|nil argv
---@return string|nil err
function M.player()
  local player = require("media.config").get().player
  if player == nil then return nil, nil end

  ---@type string[]
  local argv
  if type(player) == "string" then
    argv = { player }
  elseif type(player) == "table" and type(player[1]) == "string" then
    argv = vim.deepcopy(player)
  else
    return nil, "`player` must be a string or an argv list"
  end

  local ok, executable = pcall(require, "lib.nvim.cross.executable")
  local found = ok and executable.exists(argv[1]) or (not ok and vim.fn.executable(argv[1]) == 1)
  if not found then return nil, ("configured player not found: %s"):format(argv[1]) end

  return argv, nil
end

--- Forget whether the configured player was found, so the next `player` looks at the PATH again: lib.nvim remembers
--- the answer.
---@return nil
function M.reset()
  local player = require("media.config").get().player
  local name = type(player) == "table" and player[1] or player
  local ok, executable = pcall(require, "lib.nvim.cross.executable")
  if ok and type(name) == "string" then executable.clear(name) end
end

--- Whether this is the machine that opens files with explorer.exe: `NVIM_MACHINE_ROLE`, read as
--- `lib.nvim.cross.machine_role` reads it (any case, blanks around it ignored).
---@return boolean
local function workstation()
  return vim.trim((vim.uv or vim.loop).os_getenv("NVIM_MACHINE_ROLE") or ""):lower()
    == "workstation"
end

--- Hand `path` (absolute, backslashed) to explorer.exe, as `lib.nvim.cross.open_default` does there. It wants quotes
--- around the path, or it cuts it at a comma; a spawn that adds its own quotes would break that, so this one is
--- verbatim.
---@param path string
---@return boolean ok
---@return string|nil err
local function explorer(path)
  -- a name Windows cannot have, and one that would end the quotes
  if path:find('["%c]') then
    return false, "the path contains a double quote or a control character"
  end
  local root = vim.env.SystemRoot or vim.env.windir
  local exe = root and root:gsub("[/\\]+$", "") .. "\\explorer.exe"
    or require("media.util.start_argv")({ "explorer.exe" }, { uv = true })[1]
  local uv = vim.uv or vim.loop
  local handle, err
  handle, err = uv.spawn(
    exe,
    { args = { '"' .. path .. '"' }, verbatim = true, detached = true },
    function()
      if handle and not handle:is_closing() then handle:close() end
    end
  )
  if not handle then return false, ("%s did not start: %s"):format(exe, tostring(err)) end
  handle:unref()
  return true, nil
end

--- Whether `vim.ui.open` would open another file than `path`: it expands `$NAME` (and a leading `~`) in whatever
--- does not look like a URI to it, also when a file of exactly this name is there.
---@param path string
---@return boolean
local function rewritten_by_ui_open(path)
  if path:match("%w+:") then return false end
  if not path:find("$", 1, true) and path:sub(1, 1) ~= "~" then return false end
  return (vim.uv or vim.loop).fs_stat(path) ~= nil
end

--- Hand `path` to the system's opener as it is, without the expansion of `vim.ui.open`.
---@param path string
---@return boolean ok
---@return string|nil err
local function open_as_named(path)
  local argv
  if vim.fn.has("win32") == 1 then
    argv = { "rundll32.exe", "url.dll,FileProtocolHandler", path }
  elseif vim.fn.has("mac") == 1 then
    argv = { "open", path }
  elseif vim.fn.executable("xdg-open") == 1 then
    argv = { "xdg-open", path }
  else
    return false, "no way to open this file — set `player`, or install lib.nvim"
  end
  local spawned, why = pcall(vim.system, require("media.util.start_argv")(argv), { detach = true })
  if not spawned then
    return false,
      ("could not start %s: %s"):format(argv[1], require("media.util.start_text").text(why))
  end
  return true, nil
end

--- `path` so that a program reads it as a file: `-take.wav` is an option to it, `10:30.mp4` a protocol. A colon is
--- only taken for a part of the name when that file is there; `file:/tmp/a.mp4` stays the address it is.
---@param path string
---@param windows boolean
---@return string
local function as_file(path, windows)
  local named = require("media.util.file_arg")(path, windows)
  if named == path or path:sub(1, 1) == "-" then return named end
  return (vim.uv or vim.loop).fs_lstat(named) and named or path
end

--- Play `path`, in a configured player or in whatever the system opens it with.
---@param path string
---@return boolean ok
---@return string|nil err
function M.play(path)
  if type(path) ~= "string" or path == "" then return false, "no path given" end

  local argv, err = M.player()
  if err then return false, err end
  local windows = vim.fn.has("win32") == 1
  local named = as_file(path, windows)

  if argv then
    argv[#argv + 1] = named
    -- Deliberately not awaited: the point is that the player outlives this
    -- call. Its exit code is of no interest to anybody here, and waiting for it
    -- would block the editor for the length of the film.
    -- `pcall`ed: `vim.system` raises when the program is found and still cannot be spawned.
    local spawned, why = pcall(vim.system, require("media.util.start_argv")(argv), {})
    if not spawned then
      return false,
        ("could not start %s: %s — check `player`"):format(
          argv[1],
          require("media.util.start_text").text(why)
        )
    end
    return true, nil
  end

  -- The whole path and not `./`: `vim.ui.open` normalizes that away again, also when the caller wrote it. Windows is
  -- left alone, its openers get the whole path below and in lib.nvim.
  if not windows and (named ~= path or path:match("^%./")) then
    path = vim.fn.fnamemodify(named, ":p")
  end

  local ok_open, open_default = pcall(require, "lib.nvim.cross.open_default")
  if ok_open then return open_default(path) end

  local opts
  if windows and not path:match("^%a[%w+.-]+:") then
    path = vim.fn.fnamemodify(path, ":p"):gsub("/", "\\")
    if workstation() then return explorer(path) end
  end
  if rewritten_by_ui_open(path) then return open_as_named(path) end
  if type(vim.ui.open) == "function" then
    -- not its default command on Windows, which reads the path as command text
    if windows then opts = { cmd = { "rundll32.exe", "url.dll,FileProtocolHandler" } } end
    local ok = pcall(vim.ui.open, path, opts)
    return ok, ok and nil or "vim.ui.open failed"
  end

  return false, "no way to open this file — set `player`, or install lib.nvim"
end

return M
