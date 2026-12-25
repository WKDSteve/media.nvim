-- Two statements of the docs: without lib.nvim `:Media [path]` still describes the file, and the four
-- default keys sit under a which-key group labelled "media".
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  -- ── the fallback command (no lib.nvim composer) ────────────────────────
  local usrcmds = require("media.bindings.usrcmds")
  local bare, run = usrcmds.bare, usrcmds.run
  local calls = {}
  usrcmds.bare = function(path)
    calls[#calls + 1] = "bare " .. tostring(path)
  end
  usrcmds.run = function(action, path)
    calls[#calls + 1] = action .. " " .. vim.fs.basename(path)
  end
  usrcmds.register_fallback()
  vim.cmd("Media clip.mp4")
  vim.cmd("Media probe clip.mp4")
  vim.cmd("Media")
  usrcmds.bare, usrcmds.run = bare, run
  vim.api.nvim_del_user_command("Media")
  H.eq(
    table.concat(calls, ", "),
    "bare clip.mp4, probe clip.mp4, bare nil",
    "a first word that is no subcommand is the path"
  )

  -- ── the which-key group ────────────────────────────────────────────────
  local DEFAULTS = require("media.config.DEFAULTS")

  ---@param which_key table|boolean
  ---@return string  # "<prefix>=<group>" of every group handed to which-key
  local function groups(which_key)
    for name in pairs(package.loaded) do
      if name:match("^lib%.nvim%.bindings%.keymap") then package.loaded[name] = nil end
    end
    local seen = {}
    package.loaded["which-key"] = {
      add = function(entries)
        for _, entry in ipairs(entries) do
          if entry.group then seen[#seen + 1] = entry[1] .. "=" .. entry.group end
        end
      end,
    }
    local cfg = vim.tbl_extend("force", {}, DEFAULTS.keymaps, { which_key = which_key })
    require("media.bindings.keymaps").setup(cfg)
    package.loaded["which-key"] = nil
    return table.concat(seen, ", ")
  end

  H.eq(groups(DEFAULTS.keymaps.which_key), "<leader>M=media", "the default labels the group")
  H.eq(groups({ group = "av" }), "<leader>M=av", "a table without a prefix relabels it")
  H.eq(groups(false), "", "false registers no group")
end
