-- A text next to a recording, a picture or a PDF is not written over without a question: yes, no and <Esc>, `!` /
-- `force`, no UI, and a file that is new. The question comes before the run; only a file that came to be during the run
-- is asked about at the end, and a text that is refused then is in a buffer.
---@diagnostic disable: duplicate-set-field, need-check-nil

---@param H table
return function(H)
  local hub = require("media.hub.text")
  local output = require("media.output")
  local media = require("media")
  local notify = require("media.util.notify")
  local hook = require("lib.nvim.ui.kit.hook")
  local usrcmds = require("media.bindings.usrcmds")

  local real = {
    uis = vim.api.nvim_list_uis,
    transcribe = media.transcribe,
    available = media.transcribe_available,
    notify = notify.notify,
  }
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")

  local transcript = {
    engine = "fake",
    segments = { { s = 0, e = 1, text = "new" } },
    text = "new",
  }
  local ocr = { kind = "image", text = "new", tool = "fake" }

  ---@type string[]  the questions asked
  local asked = {}
  ---@type string|nil  the button that is pressed; nil is <Esc>
  local press = nil
  ---@type string[]
  local said = {}
  local ran = 0
  ---@type fun()|nil  what happens during a run
  local during = nil

  local function ui(there)
    vim.api.nvim_list_uis = function()
      return there and { {} } or {}
    end
  end
  local function read(path)
    return table.concat(vim.fn.readfile(path), "\n")
  end
  local function old(path)
    vim.fn.writefile({ "corrected by hand" }, path)
  end
  local function wait(what, cond)
    H.ok(vim.wait(5000, cond, 5), what)
  end
  local function heard(pattern)
    return table.concat(said, "\n"):find(pattern, 1, true) ~= nil
  end
  local function reset()
    asked, said, ran, press, during = {}, {}, 0, nil, nil
  end

  local ok, err = pcall(function()
    notify.notify = function(message)
      said[#said + 1] = tostring(message)
    end
    hook.set(function(_, opts)
      asked[#asked + 1] = opts.question
      H.eq(opts.default, "Cancel", "the safe button has the focus")
      return true, press
    end)
    media.transcribe_available = function()
      return true
    end
    media.transcribe = function(_, _, callback)
      ran = ran + 1
      vim.schedule(function()
        if during then during() end
        callback(vim.deepcopy(transcript), nil)
      end)
      return { cancel = function() end }
    end

    -- ── deliver: every file it can write ────────────────────────────────────
    for _, case in ipairs({
      {
        file = "a.mkv",
        result = { transcript = transcript },
        mode = "sidecar",
        ext = ".transcript.md",
      },
      { file = "a.mkv", result = { transcript = transcript }, mode = "srt", ext = ".srt" },
      { file = "a.mkv", result = { transcript = transcript }, mode = "vtt", ext = ".vtt" },
      { file = "a.png", result = ocr, mode = "sidecar", ext = ".ocr.md" },
    }) do
      local path = dir .. "/" .. case.file
      local text = path .. case.ext
      local function deliver(opts)
        return hub.deliver(path, case.result, case.mode, opts)
      end

      reset()
      ui(true)
      H.eq(deliver(), true, case.ext .. ": a new file is written at once")
      H.match(read(text), "new")
      H.eq(#asked, 0, case.ext .. ": without a question")

      for _, answer in ipairs({ "Cancel", "<Esc>" }) do
        reset()
        press = answer ~= "<Esc>" and answer or nil
        old(text)
        local got
        local answered = deliver({
          on_done = function(done, why, kept)
            got = { done = done, why = why, kept = kept }
          end,
        })
        H.eq(answered, nil, case.ext .. ": the answer comes later")
        wait("the outcome is reported", function()
          return got ~= nil
        end)
        H.eq(#asked, 1)
        H.ok(asked[1]:find(text, 1, true), "the question names the file")
        H.eq(got.done, false)
        H.eq(read(text), "corrected by hand", case.ext .. " " .. answer .. ": nothing is written")
        local kept = table.concat(vim.api.nvim_buf_get_lines(got.kept, 0, -1, false), "\n")
        H.match(kept, "new", "the new text is in a buffer")
        H.ok(vim.bo[got.kept].buflisted, "which :ls shows")
        H.ok(got.why:find("buffer " .. got.kept, 1, true), "and the message names")
      end

      reset()
      press = "Overwrite"
      local done
      deliver({
        on_done = function(yes)
          done = yes
        end,
      })
      wait("the outcome is reported", function()
        return done ~= nil
      end)
      H.eq(done, true)
      H.match(read(text), "new", case.ext .. ": yes writes")

      reset()
      old(text)
      H.eq(deliver({ force = true }), true, case.ext .. ": force writes at once")
      H.match(read(text), "new")
      H.eq(#asked, 0)

      reset()
      ui(false)
      old(text)
      local refused, why, kept = deliver()
      H.eq(refused, false, case.ext .. ": without a UI it is refused")
      H.ok(why:find(text, 1, true), "naming the file")
      H.ok(why:find("force = true", 1, true), "and the switch")
      H.eq(read(text), "corrected by hand")
      H.match(table.concat(vim.api.nvim_buf_get_lines(kept, 0, -1, false), "\n"), "new")
      H.eq(#asked, 0)
      vim.fn.delete(text)
    end

    -- the event of a transcript that was written follows the answer
    ui(true)
    local events = 0
    local id = vim.api.nvim_create_autocmd("User", {
      pattern = "MediaTranscriptWritten",
      callback = function()
        events = events + 1
      end,
    })
    local side = dir .. "/a.mkv.transcript.md"
    for _, step in ipairs({ { "Cancel", 0 }, { "Overwrite", 1 } }) do
      reset()
      press = step[1]
      old(side)
      local over = false
      output.deliver(dir .. "/a.mkv", transcript, "sidecar", {
        on_done = function()
          over = true
        end,
      })
      wait("answered", function()
        return over
      end)
      H.eq(events, step[2], step[1])
    end
    vim.api.nvim_del_autocmd(id)

    -- ── the commands: asked before the run ──────────────────────────────────
    usrcmds.register()
    local film = dir .. "/film.mkv"
    vim.fn.writefile({ "x" }, film)
    for _, verb in ipairs({ "transcribe", "text" }) do
      local srt = film .. ".srt"
      local function command(bang)
        vim.cmd(("Media%s %s %s out=srt"):format(bang and "!" or "", verb, film))
      end
      local function written()
        return vim.fn.filereadable(srt) == 1 and read(srt):find("new", 1, true) ~= nil
      end

      reset()
      ui(true)
      command()
      wait(verb .. ": a new file", written)
      H.eq(#asked, 0)

      reset()
      old(srt)
      press = "Cancel"
      command()
      wait("said", function()
        return heard("unchanged")
      end)
      H.eq(ran, 0, verb .. ": nothing runs after a no")
      H.eq(read(srt), "corrected by hand")

      reset()
      press = "Overwrite"
      command()
      wait(verb .. ": yes", written)
      H.eq(ran, 1)
      H.eq(#asked, 1, verb .. ": one question, not a second one after the run")

      reset()
      old(srt)
      command(true)
      wait(verb .. ": !", written)
      H.eq(#asked, 0)

      reset()
      ui(false)
      old(srt)
      command()
      H.eq(ran, 0, verb .. ": without a UI nothing runs")
      H.ok(heard(srt) and heard(":Media!"), "one message names the file and the way out")
      H.eq(read(srt), "corrected by hand")

      -- the file comes to be during the run
      for _, there in ipairs({ true, false }) do
        reset()
        ui(there)
        vim.fn.delete(srt)
        during = function()
          old(srt)
        end
        command()
        wait("the text that was not written is named", function()
          return heard("the new text is in buffer")
        end)
        H.eq(ran, 1)
        H.eq(#asked, there and 1 or 0)
        H.eq(read(srt), "corrected by hand")
      end
      vim.fn.delete(srt)
    end

    -- ── the batch of the dashboard and of the tree: one question for all ────
    local tree = require("media.integrations.tree")
    local one, two = dir .. "/one.mkv", dir .. "/two.mkv"
    local first, second = one .. ".transcript.md", two .. ".transcript.md"
    ui(true)

    reset()
    old(first)
    tree.transcribe({ one, two })
    vim.wait(100, function()
      return ran > 0
    end, 5)
    H.eq(ran, 0, "<Esc>: nothing runs")
    H.eq(#asked, 1)
    H.eq(vim.fn.filereadable(second), 0)

    reset()
    press = "Only the others"
    tree.transcribe({ one, two })
    wait("the others", function()
      return vim.fn.filereadable(second) == 1
    end)
    H.eq(read(first), "corrected by hand")
    H.eq(ran, 1)

    reset()
    old(second)
    press = "Overwrite"
    tree.transcribe({ one, two })
    wait("both", function()
      return read(first):find("new", 1, true) and read(second):find("new", 1, true)
    end)
    H.eq(#asked, 1, "one question for the batch")

    reset()
    old(first)
    H.eq(tree.transcribe(one, { force = true }), true)
    wait("force", function()
      return read(first):find("new", 1, true)
    end)
    H.eq(#asked, 0)

    reset()
    ui(false)
    old(first)
    H.eq(tree.transcribe({ one, two }), false, "without a UI: not started")
    H.eq(ran, 0)
    H.ok(heard(first))
    H.eq(read(first), "corrected by hand")
  end)

  hook.set(nil)
  vim.api.nvim_list_uis = real.uis
  media.transcribe = real.transcribe
  media.transcribe_available = real.available
  notify.notify = real.notify
  pcall(vim.api.nvim_del_user_command, "Media")
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_get_name(bufnr):find("media://not-written", 1, true) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
