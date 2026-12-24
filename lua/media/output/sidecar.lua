---@module 'media.output.sidecar'
---@brief `<file>.transcript.md` — the sidecar convention this ecosystem's
---OCR already established, generalised to any transcript.
---@description
--- Same shape as `images.ocr`'s consumer, `case/ocr.lua`: the suffix is
--- appended to the *full* file name, not swapped for the extension, so
--- `talk.mp4` and `talk.mov` do not collide and a grep hit explains itself —
--- every `*.md`-walking tool picks it up with no changes of its own.
---
--- **Staleness is by mtime, not existence.** A source video edited after its
--- sidecar was written is stale — the same rule `case/ocr.is_stale` applies,
--- for the same reason: a transcript describing an older cut of the file is
--- worse than none once it disagrees with what is actually there.
---
--- **A translation is another file**, `<file>.transcript.EN.md`: the name language.nvim gives a
--- translated copy of the transcript. Whoever looks for the transcript (`media.hub.scan`,
--- `media.hub.transcripts`, casedesk.nvim) looks for the name without a language and never takes
--- the one for the other.

local M = {}

local SUFFIX = ".transcript.md"

---@param path string
---@param task string|nil  # `"translate"`: the file of the translation
---@return string
function M.path(path, task)
  local target = require("media.core.lang").target(task)
  return path .. (target and (".transcript.%s.md"):format(target) or SUFFIX)
end

--- The media file the name of a translation belongs to, or nil: `<media file>.transcript.<LANG>.md`,
--- written by media.nvim (`EN`) or by language.nvim, which puts the target language there as it was
--- typed. Narrow on purpose: `talk.v2.md` and `talk.mp4.transcript.v2.md` are no translations.
---@param name string  # a file name or a path
---@return string|nil
function M.translation_source(name)
  local source, lang = name:match("^(.+)%.transcript%.([%w_-]+)%.md$")
  if not source or not require("media.core.lang").is_tag(lang) then return nil end
  return require("media.formats").is_media(source) and source or nil
end

--- Which of two translations of one file stands for them: the English one, which media.nvim writes
--- itself, then the first by name.
---@param path string  # the media file, spelled as in the other two
---@param one string|nil
---@param other string
---@return string
function M.first_translation(path, one, other)
  local own = M.path(path, "translate")
  if not one or other == own then return other end
  if one == own then return one end
  return one < other and one or other
end

---@param path string
---@return boolean
function M.is_stale(path)
  local uv = vim.uv or vim.loop
  local sidecar = uv.fs_stat(M.path(path))
  if not sidecar then return true end
  local source = uv.fs_stat(path)
  if not source then return false end
  return (source.mtime and source.mtime.sec or 0) > (sidecar.mtime and sidecar.mtime.sec or 0)
end

--- `[HH:MM:SS]` -- the time mark of a segment's start, whole seconds. The shape
--- `:Case log merge` (casedesk) reads a Markdown transcript by, so the spoken
--- sentences land between the log entries at the time they were said.
---@param seconds number|nil
---@return string
function M.mark(seconds)
  local total = math.floor(math.max(0, tonumber(seconds) or 0))
  return ("[%02d:%02d:%02d]"):format(
    math.floor(total / 3600),
    math.floor(total / 60) % 60,
    total % 60
  )
end

--- The body of the sidecar: one line per segment, `[HH:MM:SS] text`. A segment
--- without text is left out; a transcript without any segment keeps its flat
--- text, which is all there is.
---@param transcript Media.Transcript
---@return string
local function body(transcript)
  local segments = require("media.core.segments")
  local lines = {}
  for _, cue in ipairs(segments.cues(transcript.segments)) do
    lines[#lines + 1] = M.mark(cue.s) .. " " .. cue.text:gsub("\n", " ")
  end
  if #lines == 0 then return segments.to_text(transcript.segments or {}) end
  return table.concat(lines, "\n")
end

--- The sidecar document for one transcript.
---
--- Pure, and public, for the same reason `sidecar_content` in `case/ocr.lua`
--- is worth keeping separate from the write: the shape is assertable without
--- touching disk.
---@param path string
---@param transcript Media.Transcript
---@return string
function M.content(path, transcript)
  local name = vim.fn.fnamemodify(path, ":t")
  local by = transcript.model and (transcript.engine .. " (" .. transcript.model .. ")")
    or transcript.engine
  local target = require("media.core.lang").target(transcript.task)

  return table.concat({
    target and ("# Translation (%s) — %s"):format(target, name)
      or ("# Transcript — %s"):format(name),
    "",
    (
      "> Machine-transcribed"
      .. (target and " and translated" or "")
      .. " with %s on %s. Recognition errors are possible —"
    ):format(by, os.date("%Y-%m-%d")),
    "> correct this file rather than the source; nothing regenerates it unless",
    "> the media file itself changes.",
    "",
    body(transcript),
    "",
  }, "\n")
end

---@param path string
---@param transcript Media.Transcript
---@param opts Media.Output.DeliverOpts|nil
---@return boolean|nil ok  # nil: asked whether to overwrite, see `media.output.overwrite`
---@return string|nil err
---@return integer|nil kept
function M.write(path, transcript, opts)
  return require("media.output.overwrite").write(
    M.path(path, transcript.task),
    M.content(path, transcript),
    opts
  )
end

return M
