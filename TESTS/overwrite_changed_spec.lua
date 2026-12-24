-- The yes to "overwrite it?" is about the text that is there at that moment. The run takes minutes: a file that was
-- corrected in the meantime, on disk or in a buffer that is not saved, is asked about again at the end, each file of a
-- batch for itself; `!` / `force` never asks.
---@diagnostic disable: duplicate-set-field, need-check-nil

---@param H table
return function(H)
  local media = require("media")
  local notify = require("media.util.notify")
  local hook = require("lib.nvim.ui.kit.hook")
  local usrcmds = require("media.bindings.usrcmds")
  local tree = require("media.integrations.tree")

  local real = {
    uis = vim.api.nvim_list_uis,
    transcribe = media.transcribe,
    available = media.transcribe_available,
    notify = notify.notify,
  }
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local film, second = dir .. "/film.mkv", dir .. "/second.mkv"
  local srt = film .. ".srt"

  ---@type string[], string[], string[]  questions, the buttons pressed for them in turn, messages
  local asked, press, said = {}, {}, {}
  ---@type fun(path: string)|nil  what happens during a run
  local during = nil
  local ran = 0

  local function read(path)
    return table.concat(vim.fn.readfile(path), "\n")
  end
  local function write(path, text)
    vim.fn.writefile({ text }, path)
  end
  local function wait(what, cond)
    H.ok(vim.wait(5000, cond, 5), what)
  end
  local function heard(text)
    return table.concat(said, "\n"):find(text, 1, true) ~= nil
  end
  local function reset(buttons, meanwhile)
    asked, press, said, during, ran = {}, buttons, {}, meanwhile, 0
  end
  local function is_new(path)
    return read(path):find("new", 1, true) ~= nil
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
    media.transcribe_available = function()
      return true
    end
    media.transcribe = function(path, _, callback)
      ran = ran + 1
      vim.schedule(function()
        if during then during(path) end
        callback(
          { engine = "fake", segments = { { s = 0, e = 1, text = "new" } }, text = "new" },
          nil
        )
      end)
      return { cancel = function() end }
    end
    usrcmds.register()

    for _, verb in ipairs({ "transcribe", "text" }) do
      local function command(bang)
        vim.cmd(("Media%s %s %s out=srt"):format(bang or "", verb, film))
      end

      -- same size, and the time put back: only the text tells
      local function edit()
        local stat = vim.uv.fs_stat(srt)
        write(srt, "OLD")
        vim.uv.fs_utime(srt, stat.atime.sec, stat.mtime.sec)
      end
      write(srt, "old")
      reset({ "Overwrite", "Cancel" }, edit)
      command()
      wait(verb .. ": the kept text is named", function()
        return heard("the new text is in buffer")
      end)
      H.eq(#asked, 2, verb .. ": asked again at the end")
      H.ok(asked[2]:find("changed since", 1, true), "and told why")
      H.eq(read(srt), "OLD", "the correction is still there")

      write(srt, "old")
      reset({ "Overwrite", "Overwrite" }, edit)
      command()
      wait(verb .. ": a second yes writes", function()
        return is_new(srt)
      end)
      H.eq(#asked, 2)

      write(srt, "old")
      reset({ "Overwrite" }, function()
        write(srt, "old")
        vim.uv.fs_utime(srt, os.time() + 100, os.time() + 100)
      end)
      command()
      wait(verb .. ": a file that was only touched is written", function()
        return is_new(srt)
      end)
      H.eq(#asked, 1)

      write(srt, "old")
      reset({}, edit)
      command("!")
      wait(verb .. ": ! writes over a changed file", function()
        return is_new(srt)
      end)
      H.eq(#asked, 0)

      -- a buffer of the file with changes that are not saved
      write(srt, "old")
      local bufnr = vim.fn.bufadd(srt)
      vim.fn.bufload(bufnr)
      reset({ "Overwrite", "Cancel" }, function()
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "being corrected" })
      end)
      command()
      wait(verb .. ": unsaved changes", function()
        return heard("the new text is in buffer")
      end)
      H.eq(#asked, 2)
      H.ok(asked[2]:find("unsaved changes", 1, true))
      H.eq(read(srt), "old")
      H.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)[1], "being corrected")

      -- unsaved from before: the first question names it, and one yes is enough ...
      reset({ "Overwrite" })
      command()
      wait(verb .. ": one yes", function()
        return is_new(srt)
      end)
      H.eq(#asked, 1, verb .. ": the buffer is as it was when the yes was given")
      H.ok(asked[1]:find("unsaved changes", 1, true), "and the question said so")
      H.eq(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)[1], "being corrected")

      -- ... until somebody goes on typing there
      write(srt, "old")
      reset({ "Overwrite", "Cancel" }, function()
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "corrected further" })
      end)
      command()
      wait(verb .. ": typed on", function()
        return heard("the new text is in buffer")
      end)
      H.eq(#asked, 2)
      H.eq(read(srt), "old")

      -- ... or saves it
      reset({ "Overwrite", "Cancel" }, function()
        vim.api.nvim_buf_call(bufnr, function()
          vim.cmd("silent write!")
        end)
      end)
      command()
      wait(verb .. ": saved", function()
        return heard("the new text is in buffer")
      end)
      H.eq(#asked, 2)
      H.falsy(asked[2]:find("unsaved", 1, true))
      H.eq(read(srt), "corrected further")
      vim.api.nvim_buf_delete(bufnr, { force = true })

      -- the UI went away during the run (a remote one that was detached)
      reset({ "Overwrite" }, function()
        edit()
        vim.api.nvim_list_uis = function()
          return {}
        end
      end)
      command()
      wait(verb .. ": refused without a UI", function()
        return heard("the new text is in buffer")
      end)
      H.eq(#asked, 1)
      H.eq(read(srt), "OLD")
      vim.api.nvim_list_uis = function()
        return { {} }
      end
    end

    -- a batch: one question before it, and one for the file that was changed
    local one, two = film .. ".transcript.md", second .. ".transcript.md"
    write(one, "old")
    write(two, "old")
    reset({ "Overwrite", "Cancel" }, function(path)
      if path == film then write(two, "corrected") end
    end)
    tree.transcribe({ film, second })
    wait("the batch names the kept text", function()
      return heard("the new text is in buffer")
    end)
    H.eq(ran, 2)
    H.eq(#asked, 2)
    H.ok(is_new(one), "the unchanged one is written")
    H.falsy(asked[2]:find(one, 1, true), "without a second question")
    H.ok(asked[2]:find(two, 1, true))
    H.eq(read(two), "corrected")

    -- a batch names the ones that are open with unsaved changes
    write(one, "old")
    local open = vim.fn.bufadd(two)
    vim.fn.bufload(open)
    vim.api.nvim_buf_set_lines(open, 0, -1, false, { "being corrected" })
    reset({ "Overwrite" })
    tree.transcribe({ film, second })
    wait("both", function()
      return is_new(one) and is_new(two)
    end)
    H.eq(#asked, 1)
    local tail = asked[1]:match("Open with unsaved changes:\n(.*)")
    H.ok(tail and tail:find(two, 1, true), "named")
    H.falsy(tail:find(one, 1, true), "and only that one")
    vim.api.nvim_buf_delete(open, { force = true })

    write(one, "old")
    reset({}, function()
      write(one, "corrected")
    end)
    tree.transcribe(film, { force = true })
    wait("force", function()
      return is_new(one)
    end)
    H.eq(#asked, 0)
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
