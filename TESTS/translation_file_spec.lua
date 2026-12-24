-- `task = "translate"` yields English and goes to a file of its own: the transcript in the spoken language stays as it
-- is, and nothing that looks for the transcript takes the translation for it.
---@diagnostic disable: duplicate-set-field, need-check-nil

---@param H table
return function(H)
  local dispatcher = require("media.core.dispatcher")
  local registry = require("media.core.registry")
  local normalize = require("media.core.normalize")
  local config = require("media.config")
  local output = require("media.output")
  local kinds = require("media.hub.kinds")
  local scan = require("media.hub.scan")
  local transcripts = require("media.hub.transcripts")
  local notify = require("media.util.notify")
  local usrcmds = require("media.bindings.usrcmds")

  local real_normalize, real_notify = normalize.normalize, notify.notify
  local real_uis = vim.api.nvim_list_uis
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local film = dir .. "/talk.mkv"
  vim.fn.writefile({ "x" }, film)
  local runs = 0

  local function read(path)
    return table.concat(vim.fn.readfile(path), "\n")
  end
  local function there(path)
    return vim.fn.filereadable(path) == 1
  end
  local function wait(what, cond)
    H.ok(vim.wait(5000, cond, 5), what)
  end

  local ok, err = pcall(function()
    config.setup({
      cache = { dir = dir .. "/cache" },
      transcribe = { engine = "translation_spec" },
    })
    notify.notify = function() end
    vim.api.nvim_list_uis = function()
      return {}
    end
    normalize.normalize = function(_, callback)
      callback(dir .. "/x.wav", nil)
      return { cancel = function() end }
    end
    -- like the real ones: the spoken language in `lang`, and not a word about the task
    registry.register({
      id = "translation_spec",
      name = "fake",
      capabilities = { local_ = true, remote = false, segments = true, translate_to_en = true },
      available = function()
        return true
      end,
      transcribe = function(_, opts, callback)
        runs = runs + 1
        local text = opts.task == "translate" and "Good morning" or "Guten Morgen"
        callback({
          engine = "translation_spec",
          lang = "de",
          segments = { { s = 0, e = 1, text = text } },
          text = text,
        }, nil)
        return { cancel = function() end }
      end,
    })
    usrcmds.register()

    local events = 0
    local id = vim.api.nvim_create_autocmd("User", {
      pattern = "MediaTranscriptWritten",
      callback = function()
        events = events + 1
      end,
    })

    -- a translation alone is no transcript
    local side, translated = film .. ".transcript.md", film .. ".transcript.EN.md"
    vim.cmd("Media transcribe " .. film .. " out=sidecar task=translate")
    wait("the translation is written", function()
      return there(translated)
    end)
    H.match(read(translated), "Good morning")
    H.match(
      read(translated),
      "^# Translation %(EN%) — talk%.mkv",
      "and its title says what it is"
    )
    H.falsy(there(side), "not under the name of the transcript")
    H.eq(events, 0, "nobody is told that there is a transcript")
    H.eq(scan.status(film), "missing", "the dashboard still offers to make the transcript")
    H.eq(transcripts.status(film), nil, "and a tree shows no badge")
    H.eq(next(transcripts.scan_sync(dir).transcripts), nil)

    vim.cmd("Media transcribe " .. film .. " out=sidecar")
    wait("the transcript is written", function()
      return there(side)
    end)
    H.match(read(side), "Guten Morgen")
    H.match(read(side), "^# Transcript — talk%.mkv")
    H.eq(events, 1)
    H.eq(scan.status(film), "ok")
    H.eq(select(2, scan.status(film)), side, "what `Open the existing text` opens")
    H.match(read(translated), "Good morning", "the translation is still there")

    -- subtitles, with the transcript there first, from the cache and from a configured task
    for _, ext in ipairs({ "srt", "vtt" }) do
      vim.fn.writefile({ "Guten Morgen, von Hand" }, film .. "." .. ext)
      vim.cmd(("Media transcribe %s out=%s task=translate"):format(film, ext))
      wait(ext, function()
        return there(film .. ".EN." .. ext)
      end)
      H.match(read(film .. ".EN." .. ext), "Good morning")
      H.eq(
        read(film .. "." .. ext),
        "Guten Morgen, von Hand",
        ext .. ": the transcript is untouched"
      )
      vim.fn.delete(film .. ".EN." .. ext)
    end
    config.setup({
      cache = { dir = dir .. "/cache" },
      transcribe = { engine = "translation_spec", task = "translate" },
    })
    wait("the cache is written", function()
      return #vim.fn.glob(dir .. "/cache/*.json", true, true) >= 2
    end)
    vim.cmd("Media text " .. film .. " out=srt")
    wait("the configured task", function()
      return there(film .. ".EN.srt")
    end)
    H.eq(read(film .. ".srt"), "Guten Morgen, von Hand")

    -- an entry of the cache that an older version wrote has no `task`
    local before, got = runs, nil
    for _, entry in ipairs(vim.fn.glob(dir .. "/cache/*.json", true, true)) do
      local doc = vim.json.decode(read(entry))
      doc.task = nil
      vim.fn.writefile({ vim.json.encode(doc) }, entry)
    end
    dispatcher.transcribe(film, { task = "translate" }, function(transcript)
      got = transcript
    end)
    wait("answered from the cache", function()
      return got ~= nil
    end)
    H.eq(runs, before, "without a run")
    H.eq(output.written_path(film, "sidecar", got.task), translated)

    vim.api.nvim_del_autocmd(id)
    H.eq(kinds.is_sidecar(translated), true, "a scan does not list the translation")
    H.eq(kinds.is_sidecar(".transcript.EN.md"), false)
  end)

  vim.api.nvim_list_uis = real_uis
  normalize.normalize, notify.notify = real_normalize, real_notify
  config.setup({})
  pcall(vim.api.nvim_del_user_command, "Media")
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
