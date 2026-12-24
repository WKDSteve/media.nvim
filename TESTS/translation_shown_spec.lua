-- A recording that has only a translation: the dashboard and the badge in a tree say so, and the transcript still
-- counts as missing, so what makes missing transcripts makes this one.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local scan = require("media.hub.scan")
  local dashboard = require("media.hub.dashboard")
  local actions = require("media.hub.actions")
  local transcripts = require("media.hub.transcripts")
  local output = require("media.output")
  local tree = require("media.integrations.tree")
  local registry = require("lib.nvim.tree.registry")

  local dir = transcripts.norm(vim.fs.normalize(vim.fn.tempname()))
  vim.fn.mkdir(dir, "p")
  local now = os.time()
  local function write(name, time)
    vim.fn.writefile({ "x" }, dir .. "/" .. name)
    vim.uv.fs_utime(dir .. "/" .. name, time, time)
  end
  local result = {
    engine = "fake",
    segments = { { s = 0, e = 1, text = "hi" } },
    task = "translate",
  }

  local unsubscribe
  local ok, err = pcall(function()
    for _, name in ipairs({ "both.mkv", "bare.mkv", "only.mkv", "old.mkv", "later.mkv" }) do
      write(name, now - 1000)
    end
    write("both.mkv.transcript.md", now - 500)
    write("both.mkv.transcript.EN.md", now - 500)
    write("only.mkv.transcript.EN.md", now - 500)
    write("old.mkv.transcript.EN.md", now - 2000)
    write("gone.mkv.transcript.EN.md", now - 500) -- without its recording

    -- ── the dashboard ───────────────────────────────────────────────────────
    local entries = assert(scan.scan("path", dir))
    local rows = {}
    for _, entry in ipairs(entries) do
      rows[entry.name] = entry
    end
    H.eq(#entries, 5, "a translation is no row of its own")
    H.eq(dashboard.status_text(rows["only.mkv"]), "~ transcript: translation only")
    H.eq(dashboard.status_text(rows["old.mkv"]), "! transcript: translation only, stale")
    H.eq(dashboard.status_text(rows["bare.mkv"]), "— transcript: missing")
    H.match(dashboard.status_text(rows["both.mkv"]), "^✓ transcript")
    H.eq(rows["only.mkv"].status, "missing", "the transcript is still missing")
    H.eq(actions.default_for(rows["only.mkv"]).id, "transcribe_sidecar", "and <CR> makes it")
    H.match(dashboard.title(dir, entries), "4 missing", "the title counts it")

    -- ── the badge ───────────────────────────────────────────────────────────
    local found = transcripts.scan_sync(dir).transcripts
    H.eq(found[dir .. "/only.mkv"], "translated")
    H.eq(found[dir .. "/both.mkv"], "ok", "the transcript is what counts when both are there")
    H.eq(found[dir .. "/bare.mkv"], nil)
    H.eq(found[dir .. "/gone.mkv"], nil)

    tree.register({ badge = "txt" })
    local spec = registry.get("decorator", "transcript")
    unsubscribe = spec.subscribe(function() end, {
      roots = function()
        return { dir }
      end,
    })
    H.ok(
      vim.wait(5000, function()
        return spec.get(dir .. "/only.mkv") ~= nil
      end, 5),
      "the scan ends"
    )
    H.eq(spec.get(dir .. "/only.mkv").text, "translation")
    H.eq(spec.get(dir .. "/both.mkv").text, "txt")
    H.falsy(spec.get(dir .. "/only.mkv").hl == spec.get(dir .. "/both.mkv").hl, "another colour")

    -- written by media.nvim: the badge follows without a scan, and the transcript replaces it
    local later = dir .. "/later.mkv"
    H.eq(spec.get(later), nil)
    H.eq(output.deliver(later, result, "sidecar"), true)
    H.eq(spec.get(later).text, "translation")
    result.task = nil
    H.eq(output.deliver(later, result, "sidecar"), true)
    H.eq(spec.get(later).text, "txt")
  end)

  if unsubscribe then unsubscribe() end
  tree.unregister()
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
