-- The copies language.nvim makes of a transcript, `<file>.transcript.<LANG>.md` with the language as it was typed:
-- dashboard and tree take them for translations, and nothing else that has a word in that place.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local scan = require("media.hub.scan")
  local dashboard = require("media.hub.dashboard")
  local kinds = require("media.hub.kinds")
  local transcripts = require("media.hub.transcripts")
  local tree = require("media.integrations.tree")
  local registry = require("lib.nvim.tree.registry")

  -- ── the name ──────────────────────────────────────────────────────────────
  for _, lang in ipairs({ "DE", "de", "FR", "NB", "EN-GB", "PT-BR", "ZH-HANS", "zh_TW", "es-419" }) do
    H.eq(kinds.is_sidecar("/a/talk.mp4.transcript." .. lang .. ".md"), true, lang)
  end
  for _, name in ipairs({
    "talk.v2.md",
    "talk.de.md",
    "talk.mp4.v2.md",
    "talk.mp4.DE.md",
    "talk.transcript.DE.md", -- no media file
    "notes.txt.transcript.DE.md",
    "talk.mp4.transcript.v2.md",
    "talk.mp4.transcript.old.md",
    "talk.mp4.transcript.draft.md",
    "talk.mp4.transcript.german.md",
    "talk.mp4.transcript.de-v2.md",
    "talk.mp4.transcript.de-final.md",
    "talk.mp4.transcript.DE.txt",
    ".transcript.DE.md",
  }) do
    H.eq(kinds.is_sidecar("/a/" .. name), false, name)
  end

  local dir = transcripts.norm(vim.fs.normalize(vim.fn.tempname()))
  vim.fn.mkdir(dir, "p")
  local now = os.time()
  local function write(name, time)
    vim.fn.writefile({ "x" }, dir .. "/" .. name)
    vim.uv.fs_utime(dir .. "/" .. name, time, time)
  end

  local unsubscribe
  local ok, err = pcall(function()
    for _, name in ipairs({
      "one.mkv",
      "many.mkv",
      "own.mkv",
      "old.mkv",
      "both.mkv",
      "v2.mkv",
      "later.mkv",
    }) do
      write(name, now - 1000)
    end
    write("one.mkv.transcript.DE.md", now - 500)
    write("many.mkv.transcript.fr.md", now - 500)
    write("many.mkv.transcript.IT.md", now - 500)
    write("many.mkv.transcript.DE.md", now - 500)
    write("own.mkv.transcript.DE.md", now - 500)
    write("own.mkv.transcript.EN.md", now - 500)
    write("old.mkv.transcript.DE.md", now - 2000)
    write("both.mkv.transcript.md", now - 500)
    write("both.mkv.transcript.DE.md", now - 500)
    write("v2.mkv.transcript.v2.md", now - 500)
    write("gone.mkv.transcript.DE.md", now - 500)

    -- ── the dashboard ───────────────────────────────────────────────────────
    local rows = {}
    for _, entry in ipairs(assert(scan.scan("path", dir))) do
      rows[entry.name] = entry
    end
    H.eq(dashboard.status_text(rows["one.mkv"]), "~ transcript: translation only")
    H.eq(rows["one.mkv"].status, "missing", "the transcript is still missing")
    H.eq(vim.fs.basename(rows["one.mkv"].translation_path), "one.mkv.transcript.DE.md")
    H.eq(vim.fs.basename(rows["many.mkv"].translation_path), "many.mkv.transcript.DE.md")
    H.eq(vim.fs.basename(rows["own.mkv"].translation_path), "own.mkv.transcript.EN.md")
    H.eq(dashboard.status_text(rows["old.mkv"]), "! transcript: translation only, stale")
    H.match(dashboard.status_text(rows["both.mkv"]), "^✓ transcript")
    H.eq(dashboard.status_text(rows["v2.mkv"]), "— transcript: missing")

    -- ── the badge ───────────────────────────────────────────────────────────
    local found = transcripts.scan_sync(dir).transcripts
    local expected = {
      [dir .. "/one.mkv"] = "translated",
      [dir .. "/many.mkv"] = "translated",
      [dir .. "/own.mkv"] = "translated",
      [dir .. "/old.mkv"] = "translated",
      [dir .. "/both.mkv"] = "ok",
    }
    H.ok(vim.deep_equal(found, expected), vim.inspect(found))
    H.eq(transcripts.status(dir .. "/one.mkv"), "translated", "one file, without a scan")
    H.eq(transcripts.status(dir .. "/v2.mkv"), nil)

    tree.register({ badge = "txt" })
    local spec = registry.get("decorator", "transcript")
    unsubscribe = spec.subscribe(function() end, {
      roots = function()
        return { dir }
      end,
    })
    H.ok(
      vim.wait(5000, function()
        return spec.get(dir .. "/one.mkv") ~= nil
      end, 5),
      "the scan ends"
    )
    H.eq(spec.get(dir .. "/one.mkv").text, "translation")
    H.eq(spec.get(dir .. "/v2.mkv"), nil)

    -- language.nvim writes and somebody deletes: the folder the tree's watcher reports is enough
    local later = dir .. "/later.mkv"
    H.eq(spec.get(later), nil)
    write("later.mkv.transcript.PT-BR.md", now)
    tree.refresh_dirs({ dir })
    H.eq(spec.get(later).text, "translation")
    -- a listing that was cut short is no proof that the translation is gone
    local max = tree.MAX_DIR_ENTRIES
    for limit = 1, 18 do
      tree.MAX_DIR_ENTRIES = limit
      tree.refresh_dirs({ dir })
    end
    tree.MAX_DIR_ENTRIES = max
    H.eq(spec.get(later).text, "translation")
    vim.fn.delete(later .. ".transcript.PT-BR.md")
    tree.refresh_dirs({ dir })
    H.eq(spec.get(later), nil)
  end)

  if unsubscribe then unsubscribe() end
  tree.unregister()
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
