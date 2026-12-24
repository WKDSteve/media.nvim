-- "o" in the dashboard on a recording that has only a translation: it opens the translation and says so.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local scan = require("media.hub.scan")
  local dashboard = require("media.hub.dashboard")

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local now = os.time()
  local function write(name, time)
    vim.fn.writefile({ name }, dir .. "/" .. name)
    vim.uv.fs_utime(dir .. "/" .. name, time, time)
  end

  local said = {}
  local notify = vim.notify
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.notify = function(message, level)
    said[#said + 1] = { text = message, level = level }
  end

  local ok, err = pcall(function()
    for _, name in ipairs({ "both.mkv", "bare.mkv", "only.mkv", "old.mkv" }) do
      write(name, now - 1000)
    end
    write("both.mkv.transcript.md", now - 500)
    write("both.mkv.transcript.EN.md", now - 500)
    write("only.mkv.transcript.EN.md", now - 500)
    write("old.mkv.transcript.EN.md", now - 2000)

    local rows = {}
    for _, entry in ipairs(assert(scan.scan("path", dir))) do
      rows[entry.name] = entry
    end

    ---@param name string
    ---@return string shown  # the first line of the buffer in the window afterwards
    ---@return table message
    local function open(name)
      vim.cmd.enew()
      said = {}
      dashboard.navigate(rows[name], "open_text")
      vim.wait(20)
      return vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], said[1] or { text = "" }
    end

    local shown, message = open("only.mkv")
    H.eq(shown, "only.mkv.transcript.EN.md")
    H.match(message.text, "this is the translation$")
    H.falsy(message.level == vim.log.levels.WARN)

    shown, message = open("old.mkv")
    H.eq(shown, "old.mkv.transcript.EN.md")
    H.match(message.text, "translation — older than the file")
    H.eq(message.level, vim.log.levels.WARN)

    shown, message = open("both.mkv")
    H.eq(shown, "both.mkv.transcript.md", "the transcript, when it is there")
    H.eq(message.text, "")

    shown, message = open("bare.mkv")
    H.eq(shown, "", "nothing to open")
    H.match(message.text, "no transcript yet — press <CR>")
  end)

  vim.notify = notify
  vim.cmd.enew()
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
