-- media.config: the no-setup() snapshot and the merge. The snapshot-identity
-- assertion below only means anything the first time `M.get()` is ever called
-- in this process, before `setup()` has run. testing.nvim runs every spec file
-- in its own nvim (`isolated = "file"` in .testing.lua), so no other spec has
-- touched `media.config` yet.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local config = require("media.config")
  local DEFAULTS = require("media.config.DEFAULTS")

  -- ── before setup(): the defaults, usable on their own (`NEW-24`) ───────
  local cfg1 = config.get()
  H.eq(cfg1.frame.at, DEFAULTS.frame.at, "no setup() means the plugin's own defaults")

  -- ── the no-setup() snapshot is built once and reused, not re-copied on
  --    every call — every real caller only reads it, so this is safe, and
  --    it is what keeps a hover-triggered `core.probe`/`core.frame` call
  --    from re-walking the whole config tree on every cursor move ────────
  local cfg2 = config.get()
  H.eq(cfg1, cfg2, "two no-setup() calls return the identical table")

  -- ── setup() merges over a fresh copy of DEFAULTS, and M.get() reflects
  --    it from then on ────────────────────────────────────────────────────
  config.setup({ frame = { width = 321 } })
  local cfg3 = config.get()
  H.eq(cfg3.frame.width, 321, "an explicit option reaches M.get()")
  H.eq(cfg3.frame.at, DEFAULTS.frame.at, "an untouched key keeps its default")
  H.ok(cfg3 ~= cfg1, "setup() replaces the snapshot, not mutates it")

  -- ── a second setup() call fully replaces the first, not merges onto it ──
  config.setup({ timeout_ms = 999 })
  local cfg4 = config.get()
  H.eq(cfg4.timeout_ms, 999, "the new setup() call's own option")
  H.eq(cfg4.frame.width, DEFAULTS.frame.width, "the previous setup() call's option is gone")

  -- ── a wrongly typed option is reported and dropped, the default applies ──
  local clean, problems = config.validate({
    timeout_ms = "slow",
    frame = { at = true, width = 5 },
    window = { args = {} },
  })
  H.eq(#problems, 2, "two wrongly typed options are reported")
  H.eq(clean.timeout_ms, nil, "the invalid timeout_ms is dropped")
  H.eq(clean.frame.at, nil, "the invalid frame.at is dropped")
  H.eq(clean.frame.width, 5, "a valid sibling is kept")
  local same, none = config.validate({ frame = { at = 3 } })
  H.eq(#none, 0, "a number is a valid frame.at")
  H.eq(same.frame.at, 3, "a valid table is returned unchanged")

  -- ── a key no option has is reported (ERR-50), free-form ones are not ───
  H.eq(
    table.concat(
      config.unknown_keys({ timout_ms = 1, frame = { widht = 2 }, tree = { keys = { paly = "x" } } }),
      ", "
    ),
    "frame.widht, timout_ms, tree.keys.paly",
    "typos are reported with their path"
  )
  H.eq(#config.unknown_keys({
    player = { "mpv" },
    keymaps = { anything = "x" },
    bin = { ["whisper-cli"] = "w" },
    cache = { dir = "d" },
    frames = { from = 1 },
    transcribe = { lang = "de", auto = { "a" }, whisper_cpp = { model = "m" } },
    window = { args = { "--x" } },
    tree = false,
  }), 0, "free-form keys and options without a default are accepted")
  do
    local notify = require("media.util.notify")
    local warn, said = notify.warn, {}
    notify.warn = function(message)
      said[#said + 1] = message
    end
    config.setup({ timout_ms = 1 })
    notify.warn = warn
    H.eq(#said, 1, "setup() says so, once")
    H.eq(said[1], "unknown option(s): timout_ms", "... naming the key")
  end

  -- Leave config at the defaults for whichever spec runs next — this module
  -- has no reset(); a bare setup({}) is the equivalent every other spec that
  -- calls setup() already uses for the same cleanup.
  config.setup({})
end
