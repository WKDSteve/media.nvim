---@module 'media.output'
---@brief Delivering a finished transcript: a buffer, a sidecar, or subtitles.
---@description
--- Four routes. `"buffer"` is the OCR precedent's own reasoning
--- (`images.ocr`'s module header, and `MEDIA-TO-TEXT.md` section 5): put the
--- text somewhere the reader can look at and correct it before spending a
--- network call translating it, rather than this plugin guessing whether the
--- transcript is already good enough to write straight to disk. `"sidecar"`
--- writes the `.transcript.md` this ecosystem's OCR established. `"srt"` and
--- `"vtt"` write subtitles — phase 1 of ROADMAP.md's "Transcription", and what
--- mandatory per-segment timestamps existed for all along.
---
--- **An unknown mode is an error, not a buffer.** This module used to treat
--- everything that was not `"sidecar"` as a request for a buffer, which meant
--- `:Media transcribe out=str` opened a scratch window and said nothing about
--- it — the reader waited minutes for subtitles and got a typo silently
--- honoured as something else. `M.is_mode` exists so the *caller* can reject
--- it before the run starts rather than after.

local M = {}

---@internal
--- The subtitle writers, by mode. Both modules expose the same two functions
--- (`path` and `serialize`), so a third format is a line here plus a module
--- rather than another branch in `deliver`.
local SUBTITLES = {
  srt = "media.output.srt",
  vtt = "media.output.vtt",
}

--- Every mode `M.deliver` accepts, in the order help text lists them.
---@type string[]
M.MODES = { "buffer", "sidecar", "srt", "vtt" }

--- Whether `mode` is one this module can deliver. `nil` and `""` mean "the
--- configured default", which always is one.
---
--- Meant to be called *before* a run starts, not after: transcription is
--- minutes (ROADMAP.md, "Risks and known traps"), and finding the typo in
--- `out=` once the engine has finished wastes the entire wait.
---@param mode string|nil
---@return boolean
function M.is_mode(mode)
  if mode == nil or mode == "" then return true end
  return mode == "buffer" or mode == "sidecar" or SUBTITLES[mode] ~= nil
end

--- The task of a run that was asked for `requested`: that one, or the configured one.
---@param requested string|nil
---@return string
function M.task(requested)
  if type(requested) == "string" and requested ~= "" then return requested end
  return require("media.config").get().transcribe.task
end

--- The file `mode` writes for `path`, or `nil` when it writes none.
---
--- The one place that knows, so a caller can report "wrote …" for every
--- file-producing mode without keeping a copy of the mapping — which is how a
--- command ends up still naming the only file it knew about before subtitles
--- existed.
---@param path string
---@param mode string|nil
---@param task string|nil  # `transcript.task`, or `M.task()` before a run: a translation has a file of its own
---@return string|nil
function M.written_path(path, mode, task)
  if mode == "sidecar" then return require("media.output.sidecar").path(path, task) end
  local subtitle = mode and SUBTITLES[mode] or nil
  if subtitle then return require(subtitle).path(path, task) end
  return nil
end

--- Put `transcript` where `mode` says.
---
--- A file that is there already is written over only after a question, or with
--- `opts.force`. The question is answered later: the call then returns nil, and
--- `opts.on_done` gets the outcome. Without a UI it is refused (false). Either
--- way a text that was not written is in a buffer, see `media.output.overwrite`.
---@param path string
---@param transcript Media.Transcript
---@param mode Media.Output.Mode|nil
---@param opts Media.Output.DeliverOpts|nil
---@return boolean|nil ok  # nil: the question is open
---@return string|nil err
---@return integer|nil kept  # the buffer that holds a text that was refused
function M.deliver(path, transcript, mode, opts)
  opts = opts or {}
  if mode == "sidecar" then
    -- Whoever shows files learns that this one has a transcript now (the badge of
    -- `media.integrations.tree`), without looking for it. A translation is not the transcript, and
    -- has an event of its own.
    ---@param ok boolean|nil
    local function announce(ok)
      if not ok then return end
      local translated = require("media.core.lang").target(transcript.task) ~= nil
      pcall(vim.api.nvim_exec_autocmds, "User", {
        pattern = translated and "MediaTranslationWritten" or "MediaTranscriptWritten",
        modeline = false,
        data = { path = path },
      })
    end
    local ok, err, kept = require("media.output.sidecar").write(path, transcript, {
      force = opts.force,
      approved = opts.approved,
      on_done = function(ok, err, kept)
        announce(ok)
        if opts.on_done then
          opts.on_done(ok, err, kept)
        elseif not ok then
          require("media.util.notify").notify(err or "could not write", vim.log.levels.WARN)
        end
      end,
    })
    announce(ok)
    return ok, err, kept
  end

  local subtitle = mode and SUBTITLES[mode] or nil
  if subtitle then
    local writer = require(subtitle)
    return require("media.output.overwrite").write(
      writer.path(path, transcript.task),
      writer.serialize(transcript),
      opts
    )
  end

  if not M.is_mode(mode) then
    return false,
      ("unknown output mode %q — expected one of %s"):format(
        tostring(mode),
        table.concat(M.MODES, ", ")
      )
  end

  local ok, ui = pcall(require, "media.ui")
  if not ok then return false, "media.ui not available" end
  ui.show_text(
    require("media.core.segments").to_text(transcript.segments),
    (" media: %s — %s "):format(
      vim.fn.fnamemodify(path, ":t"),
      require("media.core.lang").target(transcript.task) and "translation" or "transcript"
    )
  )
  return true, nil
end

return M
