-- A `$NAME` in a file name is part of the name. Expanded, the yes to "overwrite it?" was about another file: the text
-- went there, and what was noted at the yes was read from there.
---@diagnostic disable: duplicate-set-field, need-check-nil

---@param H table
return function(H)
  local media = require("media")
  local notify = require("media.util.notify")
  local hook = require("lib.nvim.ui.kit.hook")
  local output = require("media.output")
  local overwrite = require("media.output.overwrite")
  local usrcmds = require("media.bindings.usrcmds")

  local real = {
    uis = vim.api.nvim_list_uis,
    transcribe = media.transcribe,
    notify = notify.notify,
  }
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  vim.env.MEDIA_SPEC_NAME = "elsewhere"
  local film = dir .. "/$MEDIA_SPEC_NAME.mp4"
  local side, wrong = film .. ".transcript.md", dir .. "/elsewhere.mp4.transcript.md"
  local transcript =
    { engine = "fake", segments = { { s = 0, e = 1, text = "new" } }, text = "new" }

  ---@type string[], string[], string[]
  local asked, press, said = {}, {}, {}
  ---@type fun()|nil
  local during = nil

  local function read(path)
    local fd = assert(io.open(path, "r"))
    local text = fd:read("*a")
    fd:close()
    return text
  end
  local function write(path, text)
    local fd = assert(io.open(path, "w"))
    fd:write(text)
    fd:close()
  end
  local function wait(what, cond)
    H.ok(vim.wait(5000, cond, 5), what)
  end
  local function reset(buttons, meanwhile)
    asked, press, said, during = {}, buttons, {}, meanwhile
    write(side, "old")
    write(wrong, "another recording's")
  end

  local ok, err = pcall(function()
    vim.api.nvim_list_uis = function()
      return { {} }
    end
    notify.notify = function(message)
      said[#said + 1] = tostring(message)
    end
    hook.set(function(_, opts)
      asked[#asked + 1] = opts.question
      return true, press[#asked]
    end)
    media.transcribe = function(_, _, callback)
      vim.schedule(function()
        if during then during() end
        callback(vim.deepcopy(transcript), nil)
      end)
      return { cancel = function() end }
    end

    -- the question at the end
    reset({ "Overwrite" })
    local done
    output.deliver(film, transcript, "sidecar", {
      on_done = function(yes)
        done = yes
      end,
    })
    wait("answered", function()
      return done ~= nil
    end)
    H.eq(read(wrong), "another recording's", "the other recording's text is left alone")
    H.match(read(side), "new", "the file that was asked about is written")

    -- the yes from before the run
    H.eq(overwrite.approve(side).path, side)
    reset({ "Overwrite" })
    usrcmds.run("transcribe", film, { output = "sidecar" })
    wait("one yes is enough while the file is as it was", function()
      return read(side):find("new", 1, true) ~= nil
    end)
    H.eq(#asked, 1)
    H.eq(read(wrong), "another recording's")

    reset({ "Overwrite", "Cancel" }, function()
      write(side, "corrected")
    end)
    usrcmds.run("transcribe", film, { output = "sidecar" })
    wait("a change is seen", function()
      return table.concat(said, "\n"):find("the new text is in buffer", 1, true) ~= nil
    end)
    H.eq(#asked, 2)
    H.ok(asked[2]:find(side, 1, true), "the question names the file as it is called")
    H.eq(read(side), "corrected")

    -- unsaved changes: those of this file's buffer count, those of the other one's do not
    for _, case in ipairs({ { path = side, asks = 2 }, { path = wrong, asks = 1 } }) do
      local bufnr = vim.fn.bufadd(case.path)
      reset({ "Overwrite", "Overwrite" }, function()
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "being corrected" })
      end)
      vim.fn.bufload(bufnr)
      usrcmds.run("transcribe", film, { output = "sidecar" })
      wait("written", function()
        return read(side):find("new", 1, true) ~= nil
      end)
      H.eq(#asked, case.asks, case.path)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end)

  hook.set(nil)
  vim.api.nvim_list_uis = real.uis
  media.transcribe = real.transcribe
  notify.notify = real.notify
  vim.env.MEDIA_SPEC_NAME = nil
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_get_name(bufnr):find("media://not-written", 1, true) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
