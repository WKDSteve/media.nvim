---@module 'media.output.overwrite'
---@brief Ask before a file that is there already is written over.
---@description
--- The texts next to a recording, a picture or a PDF are meant to be corrected by hand, so writing one a
--- second time is a question, not a default. `force` (`:Media!`) answers it beforehand; without a UI there
--- is nobody to ask, and the write is refused.
---
--- **A text that was not written is not lost.** It took minutes to make, so it is left in a listed buffer,
--- and the message names that buffer.

local M = {}

local uv = vim.uv or vim.loop

local OVERWRITE, CANCEL = "Overwrite", "Cancel"

--- A file as it was when the reader agreed to have it written over.
---@class Media.Output.Approval
---@field path string  # absolute; the yes was about this file and no other
---@field text string|nil  # what it held; nil when it could not be read
---@field stat string  # size and time, for a file that cannot be read
---@field unsaved string  # the unsaved changes there were, which the question named

--- What delivering a text accepts.
---@class Media.Output.DeliverOpts
---@field force boolean|nil  # write over an existing file without a question
---@field approved Media.Output.Approval|nil  # the yes from before the run: no second question while the file is as it was
---@field on_done (fun(ok: boolean, err: string|nil, kept: integer|nil): nil)|nil  # the outcome, only when the call itself returned nil because it had to ask; `kept` is the buffer that holds a text that was not written

---@param path string|nil
---@return boolean
function M.exists(path)
  local stat = path and uv.fs_stat(path)
  -- a pipe or a device holds no text that could be lost
  return stat ~= nil and stat.type == "file"
end

---@return boolean
function M.headless()
  return #vim.api.nvim_list_uis() == 0
end

---@param path string
---@return string
local function absolute(path)
  -- a `$NAME` in a file name is part of the name
  return vim.fs.normalize(vim.fn.fnamemodify(path, ":p"), { expand_env = false })
end

---@internal
--- The open buffers of `path` with changes that are not in the file, each with its change counter:
--- the same string as long as nobody goes on typing there. Empty without one.
---@param path string
---@return string
local function unsaved(path)
  path = absolute(path)
  local real = uv.fs_realpath(path)
  local found = {}
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if
      vim.api.nvim_buf_is_loaded(bufnr)
      and vim.bo[bufnr].modified
      and vim.bo[bufnr].buftype == ""
    then
      local name = vim.api.nvim_buf_get_name(bufnr)
      if name ~= "" and (absolute(name) == path or (real and uv.fs_realpath(name) == real)) then
        found[#found + 1] = ("%d:%d"):format(bufnr, vim.api.nvim_buf_get_changedtick(bufnr))
      end
    end
  end
  return table.concat(found, " ")
end

--- Note what `path` holds now, at the moment of a yes. The run that follows takes minutes, in which
--- the reader may well go on correcting the file.
---@param path string
---@return Media.Output.Approval
function M.approve(path)
  path = absolute(path)
  local fd = io.open(path, "rb")
  local text = fd and fd:read("*a") or nil
  if fd then fd:close() end
  local stat = uv.fs_stat(path)
  return {
    path = path,
    text = text,
    unsaved = unsaved(path),
    stat = stat and ("%d %d.%d"):format(stat.size, stat.mtime.sec, stat.mtime.nsec) or "",
  }
end

---@internal
--- Whether the yes still holds: the same file, with the text it had, and no unsaved changes in a
--- buffer of it but those from before the yes. The text decides and not the time, so a file that was
--- only touched is no second question.
---@param approved Media.Output.Approval|nil
---@param path string
---@return boolean
local function still_approved(approved, path)
  path = absolute(path)
  if not approved or approved.path ~= path then return false end
  local now = M.approve(path)
  if now.unsaved ~= "" and now.unsaved ~= approved.unsaved then return false end
  if approved.text and now.text then return approved.text == now.text end
  return approved.stat == now.stat
end

---@internal
---@param paths string[]
---@return string
local function names(paths)
  local shown = vim.list_slice(paths, 1, 5)
  if #paths > #shown then shown[#shown + 1] = ("and %d more"):format(#paths - #shown) end
  return table.concat(shown, "\n")
end

--- Why nothing is written without a UI, and what to do about it.
---@param paths string[]
---@return string
function M.refusal(paths)
  return ("%s\nalready there, not overwritten: no UI to ask in. `:Media!` (in Lua `force = true`) overwrites"):format(
    names(paths)
  )
end

--- Ask about `paths`. Dismissing the dialog is "Cancel". Not for a session without a UI.
---@param paths string[]
---@param extra { note: string|nil, choice: string|nil }|nil  # `note`: a line below the names; `choice`: a further button
---@param on_answer fun(overwrite: boolean, choice: string|nil): nil  # `choice` when the further button was picked
---@return nil
function M.ask(paths, extra, on_answer)
  extra = extra or {}
  local question = ("%s\n%s"):format(
    names(paths),
    #paths == 1 and "is already there. Overwrite it?" or "are already there. Overwrite them?"
  )
  local open = vim.tbl_filter(function(path)
    return unsaved(path) ~= ""
  end, paths)
  if #paths == 1 and #open == 1 then
    question = question .. "\nIt is open with unsaved changes."
  elseif #open > 0 then
    question = question .. "\nOpen with unsaved changes:\n" .. names(open)
  end
  if extra.note then question = question .. "\n" .. extra.note end
  local choices = extra.choice and { OVERWRITE, extra.choice, CANCEL } or { OVERWRITE, CANCEL }

  ---@param label string|nil
  local function answer(label)
    on_answer(label == OVERWRITE, label ~= nil and label == extra.choice and label or nil)
  end

  local ok, confirm = pcall(require, "lib.nvim.ui.kit.confirm")
  if ok and type(confirm.ask) == "function" then
    -- `ask`, not `open`: it waits for a dialog that is open instead of closing it
    confirm.ask({
      title = "media",
      question = question,
      choices = choices,
      default = CANCEL,
      kind = "warn",
      on_answer = answer,
    })
    return
  end
  answer(choices[vim.fn.confirm(question, table.concat(choices, "\n"), #choices, "Warning")])
end

---@internal
--- Leave a text that was not written in a listed buffer of its own.
---@param path string  # the file it was meant for
---@param content string
---@return integer bufnr
local function keep(path, content)
  local bufnr = vim.api.nvim_create_buf(true, true)
  local lines = vim.split(content, "\n", { plain = true })
  if #lines > 1 and lines[#lines] == "" then lines[#lines] = nil end
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  -- the number keeps the names apart when it happens twice for one file
  pcall(vim.api.nvim_buf_set_name, bufnr, ("media://not-written/%d/%s"):format(bufnr, path))
  return bufnr
end

--- Write `content` to `path`, after a question when the file is there.
---@param path string
---@param content string
---@param opts Media.Output.DeliverOpts|nil
---@return boolean|nil ok  # nil: the question is open, `opts.on_done` gets the outcome
---@return string|nil err
---@return integer|nil kept  # the buffer that holds the text when it was refused
function M.write(path, content, opts)
  opts = opts or {}
  if opts.force or not M.exists(path) or still_approved(opts.approved, path) then
    return require("media.util.write").write(path, content)
  end

  if M.headless() then
    local kept = keep(path, content)
    return false, ("%s\nthe new text is in buffer %d"):format(M.refusal({ path }), kept), kept
  end

  -- the answer may come after a `:cd`
  path = absolute(path)
  local note = "Cancel keeps the new text in a buffer."
  if opts.approved and opts.approved.path == path then
    note = "It was changed since you agreed. " .. note
  end
  M.ask({ path }, { note = note }, function(overwrite)
    local ok, err, kept
    if overwrite then
      ok, err = require("media.util.write").write(path, content)
    else
      kept = keep(path, content)
      ok = false
      err = ("%s was not overwritten; the new text is in buffer %d (:buffer %d)"):format(
        path,
        kept,
        kept
      )
    end
    if opts.on_done then
      opts.on_done(ok, err, kept)
    elseif not ok then
      require("media.util.notify").notify(err or "could not write", vim.log.levels.WARN)
    end
  end)
  return nil, "waiting for an answer"
end

return M
