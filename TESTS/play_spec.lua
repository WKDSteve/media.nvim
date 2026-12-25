-- media.core.play: the argument validation and configured-player resolution
-- that run before anything is actually spawned. `vim.system` itself is never
-- exercised here — the point of `M.play` is that the player outlives
-- the call, and a test that actually launched one would leak a process.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local play = require("media.core.play")
  local config = require("media.config")

  -- ── M.play rejects an unusable path before anything is resolved ────────
  -- A real caller could pass nil (e.g. a keymap with nothing under the
  -- cursor); the annotation is non-nilable because every *documented* caller
  -- guards it first, so the nil case is exercised here regardless.
  ---@diagnostic disable-next-line: param-type-mismatch
  local ok1, err1 = play.play(nil)
  H.eq(ok1, false, "a nil path is rejected")
  H.match(err1, "no path given", "...with a message naming the problem")

  local ok2, err2 = play.play("")
  H.eq(ok2, false, "an empty path is rejected the same way")
  H.match(err2, "no path given", "")

  -- ── M.player(): no configuration means no configured player, not an
  --    error — the system default is the supported "no config" case ─────
  config.setup({})
  local argv0, perr0 = play.player()
  H.eq(argv0, nil, "nothing configured, nothing resolved")
  H.eq(perr0, nil, "and that is not an error")

  -- ── M.player(): a string is turned into a one-element argv ─────────────
  -- "nvim" is used as the "found on PATH" case rather than mpv/vlc: this
  -- suite is running inside nvim, so it is the one binary guaranteed to be
  -- on PATH without depending on what is installed on the machine.
  config.setup({ player = "nvim" })
  local argv1, perr1 = play.player()
  H.eq(perr1, nil, "a real, found binary resolves without error")
  H.eq_list(argv1, { "nvim" }, "a string config becomes a one-element argv")

  -- ── M.player(): a table config is copied, not aliased ───────────────────
  config.setup({ player = { "nvim", "--headless" } })
  local argv2 = play.player()
  H.eq_list(argv2, { "nvim", "--headless" }, "a table argv is used as given")
  argv2[1] = "mutated"
  local argv2_again = play.player()
  H.eq(argv2_again[1], "nvim", "player() hands out a copy, not the config table itself")

  -- ── M.player(): a binary that cannot be found is a real error ──────────
  config.setup({ player = "__play_spec_missing_binary__" })
  local argv3, perr3 = play.player()
  H.eq(argv3, nil, "an unfindable configured player resolves to nothing")
  H.match(perr3, "not found", "...and says so")
  H.match(perr3, "__play_spec_missing_binary__", "...naming what was configured")

  -- ── a player installed while Neovim was suspended is found after it ─────
  for _, form in ipairs({ "a string", "a list" }) do
    local tool = "__play_spec_late__"
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    local path = vim.env.PATH
    local ok_run, err_run = pcall(function()
      vim.env.PATH = dir
      config.setup({ player = form == "a string" and tool or { tool, "--fs" } })
      require("media.bindings.autocmds").setup()
      play.reset()
      H.eq(play.player(), nil, form .. ": not installed yet")
      local file = dir .. "/" .. tool .. (vim.fn.has("win32") == 1 and ".exe" or "")
      vim.fn.writefile({ "" }, file)
      if vim.fn.has("win32") == 0 then vim.uv.fs_chmod(file, 493) end
      vim.api.nvim_exec_autocmds("VimResume", { group = "MediaNvim" })
      H.eq((play.player() or {})[1], tool, form .. ": installed, and found after the suspend")
    end)
    vim.env.PATH = path
    play.reset()
    vim.fn.delete(dir, "rf")
    assert(ok_run, err_run)
  end

  -- ── M.player(): neither a string nor an argv list is a config error ────
  -- Deliberately an invalid shape, to exercise M.player()'s own guard.
  ---@diagnostic disable-next-line: assign-type-mismatch
  config.setup({ player = 42 })
  local argv4, perr4 = play.player()
  H.eq(argv4, nil, "a number is not a valid player config")
  H.match(perr4, "string or an argv list", "the error explains the two accepted shapes")

  config.setup({ player = {} })
  local argv5, perr5 = play.player()
  H.eq(argv5, nil, "an empty table has no argv[1] to run")
  H.match(perr5, "string or an argv list", "")

  -- ── an mpv that cannot be started: an error, never a raise ─────────────
  -- `bin.mpv` is honoured as given even when it names nothing (core.bin), so
  -- the spawn itself is what fails; nothing is started.
  config.setup({ bin = { mpv = "E:/__play_spec__/does-not-exist.exe" } })
  require("media.core.bin").reset("mpv")
  local raised_ok, raise = pcall(function()
    local handle, werr = require("media.core.player").start("E:/__play_spec__/clip.mp4")
    H.eq(handle, nil, "player.start: no handle from an mpv that cannot start")
    H.match(werr, "could not start mpv", "player.start says so")

    local got_handle, got_err
    require("media.core.audio").start("E:/__play_spec__/clip.mp4", {}, function(h, e)
      got_handle, got_err = h, e
    end)
    H.eq(got_handle, nil, "audio.start: no handle either")
    H.match(got_err, "could not start mpv", "audio.start calls back with the reason")
  end)
  require("media.core.bin").reset("mpv")
  config.setup({})
  H.ok(raised_ok, "starting mpv must not raise: " .. tostring(raise))
end
