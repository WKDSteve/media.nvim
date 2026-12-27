-- `:Media transcribe talk.mp4 out=sidecar` and `:Media text` run for minutes: a `:cd` in the meantime must not move
-- the file that is written to another folder.

---@param H table
return function(H)
  local usrcmds = require("media.bindings.usrcmds")
  local media = require("media")
  local hub = require("media.hub.text")

  local base = vim.fs.normalize(vim.fn.tempname())
  local source, other = base .. "/source", base .. "/other"
  vim.fn.mkdir(source, "p")
  vim.fn.mkdir(other, "p")
  vim.fn.writefile({ "" }, source .. "/talk.mp4")
  local cwd = vim.fn.getcwd()

  local real_transcribe, real_run, real_tool = media.transcribe, hub.run, hub.tool
  local finish
  local transcript =
    { engine = "stub", segments = { { s = 0, e = 1, text = "hello" } }, text = "hello" }

  local ok, err = pcall(function()
    media.transcribe = function(_, _, callback)
      finish = function()
        callback(transcript, nil)
      end
      return { cancel = function() end }
    end
    hub.tool = function()
      return { ok = true, tool = "stub" }
    end
    hub.run = function(_, _, callback)
      finish = function()
        callback({ kind = "video", tool = "stub", text = "hello", transcript = transcript }, nil)
      end
    end

    for _, action in ipairs({ "transcribe", "text" }) do
      vim.cmd.cd(vim.fn.fnameescape(source))
      usrcmds.run(action, "talk.mp4", { output = "sidecar" })
      vim.cmd.cd(vim.fn.fnameescape(other))
      finish()
      local sidecar = "talk.mp4.transcript.md"
      H.eq(vim.fn.filereadable(source .. "/" .. sidecar), 1, action .. ": next to the recording")
      H.eq(vim.fn.filereadable(other .. "/" .. sidecar), 0, action .. ": not in the folder of now")
      vim.fn.delete(source .. "/" .. sidecar)
    end
  end)

  media.transcribe, hub.run, hub.tool = real_transcribe, real_run, real_tool
  vim.cmd.cd(vim.fn.fnameescape(cwd))
  vim.fn.delete(base, "rf")
  if not ok then error(err, 0) end
end
