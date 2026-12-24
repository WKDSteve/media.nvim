-- The dashboard's right-click menu: it acts on the row under the pointer, and below the last row only on a marked set.
--
-- A headless run has no pointer, so an embedded Neovim with an attached screen gets real clicks (`nvim_input_mouse`).
-- `contextmenu.open` is a stand-in there that keeps the items, and `media.hub.text.tool` answers
-- without looking for a program: nothing is run.

---@param H table
return function(H)
  local tmp = vim.fn.tempname()
  vim.fn.mkdir(tmp, "p")
  local env = {}
  for _, name in ipairs({ "STATE", "DATA", "CACHE", "CONFIG" }) do
    env["XDG_" .. name .. "_HOME"] = tmp .. "/" .. name:lower()
  end
  local chan = vim.fn.jobstart(
    { vim.v.progpath, "--embed", "--clean", "-n", "-i", "NONE" },
    { rpc = true, env = env }
  )
  assert(chan > 0, "could not start an embedded Neovim")

  local function lua(code, ...)
    return vim.rpcrequest(chan, "nvim_exec_lua", code, { ... })
  end

  ---Right-click a screen cell (1-based). Answers the names of the menu, one string, "" when none opened.
  ---@param row integer
  ---@param col integer
  ---@return string
  local function click(row, col)
    lua("_G.ITEMS, _G.SEEN = {}, false")
    vim.rpcrequest(chan, "nvim_command", "redraw")
    vim.rpcrequest(chan, "nvim_input_mouse", "right", "press", "", 0, row - 1, col - 1)
    vim.rpcrequest(chan, "nvim_input_mouse", "right", "release", "", 0, row - 1, col - 1)
    vim.wait(3000, function()
      return lua("return _G.SEEN")
    end, 5)
    assert(lua("return _G.SEEN"), "the click was not read")
    return lua([[
      return table.concat(vim.tbl_map(function(item) return item.name end, _G.ITEMS), ", ")
    ]])
  end

  local done, err = pcall(function()
    vim.rpcrequest(chan, "nvim_ui_attach", 120, 30, {})
    lua("vim.o.runtimepath = ...", vim.o.runtimepath)
    lua([[
      vim.o.mouse, vim.o.mousemodel, vim.o.mousetime = "a", "extend", 0
      vim.notify = function() end
      local contextmenu = require("lib.nvim.contextmenu")
      contextmenu.open = function(items) _G.ITEMS = items end
      -- a lib.nvim whose bind_buffer does not tell the provider what was clicked is older than this spec
      local bind = contextmenu.bind_buffer
      contextmenu.bind_buffer = function(buf, provider, opts)
        return bind(buf, function(...)
          _G.TOLD = select("#", ...) > 0
          return provider(...)
        end, opts)
      end
      vim.on_key(function(key)
        if vim.fn.keytrans(key):find("RightRelease") then
          vim.schedule(function() _G.SEEN = true end)
        end
      end)
    ]])
    lua([[
      require("media.hub.text").tool = function() return { ok = true, tool = "stand-in" } end
      require("media.hub.dashboard").pick = function(chosen)
        _G.PICKED = table.concat(vim.tbl_map(function(entry) return entry.name end, chosen), " ")
      end
      _G.STATE = { entries = {}, marked = {} }
      for i, name in ipairs({ "a.png", "b.png", "c.png" }) do
        _G.STATE.entries[i] = { name = name, path = "/media/" .. name, kind = "image", status = "missing" }
      end
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a.png", "b.png", "c.png" })
      require("media.integrations.menu").bind(0, vim.api.nvim_get_current_win(), _G.STATE)
      _G.pick = function() _G.PICKED = nil _G.ITEMS[2].cmd() return _G.PICKED end
    ]])

    H.ok(click(2, 3) ~= "", "a click on a row opens the menu")
    if not lua("return _G.TOLD") then
      print(
        "n/a  lib.nvim's contextmenu.bind_buffer does not tell what was clicked (older checkout)"
      )
      return
    end
    H.eq(lua("return _G.pick()"), "b.png", "it acts on the clicked row")
    H.eq(click(9, 3), "", "below the last row: no menu for the row the cursor is on")
    lua([[_G.STATE.marked["/media/a.png"] = true]])
    H.ok(click(9, 3) ~= "", "below the last row with a marked set: the menu for the set")
    H.eq(lua("return _G.pick()"), "a.png", "it acts on the marked set")
  end)
  vim.fn.jobstop(chan)
  vim.fn.jobwait({ chan }, 3000)
  vim.fn.delete(tmp, "rf")
  if not done then error(err, 0) end
end
