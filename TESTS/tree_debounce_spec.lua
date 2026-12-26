-- TESTS/tree_debounce_spec.lua -- the delayed rescan of `media.integrations.tree`: a change is followed by one scan,
-- and a scan that is already queued does not run once the last tree has left.
---@diagnostic disable: duplicate-set-field

---@param H table
return function(H)
  local tree = require("media.integrations.tree")
  local registry = require("lib.nvim.tree.registry")
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local cwd = vim.fn.getcwd()
  vim.api.nvim_set_current_dir(dir)
  local ms, rescan, schedule = tree.DEBOUNCE_MS, tree.rescan, vim.schedule

  H.ok(tree.register())
  local leave = registry.get("decorator", "transcript").subscribe(function() end)
  local runs = 0
  tree.rescan = function()
    runs = runs + 1
  end
  tree.DEBOUNCE_MS = 10
  local function changed()
    vim.api.nvim_exec_autocmds("User", { pattern = "FiletreeChanged", modeline = false })
  end

  changed()
  changed()
  H.ok(
    vim.wait(2000, function()
      return runs > 0
    end, 5),
    "a change is followed by a scan"
  )
  vim.wait(50)
  H.eq(runs, 1, "two changes, one scan")

  -- hold what is scheduled: the delay has run out, the scan is queued and has not run yet
  local held = {}
  vim.schedule = function(fn)
    held[#held + 1] = fn
  end
  changed()
  vim.wait(200)
  vim.schedule = schedule
  H.ok(#held > 0, "the scan is queued")
  leave()
  for _, fn in ipairs(held) do
    fn()
  end
  H.eq(runs, 1, "nothing runs once the last tree has left")

  tree.DEBOUNCE_MS, tree.rescan = ms, rescan
  tree.unregister()
  vim.api.nvim_set_current_dir(cwd)
  vim.fn.delete(dir, "rf")
end
