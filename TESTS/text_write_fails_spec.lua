-- The text next to a recording, a picture or a PDF is one the reader is asked to correct by hand. A write
-- that fails half-way (disk full) must leave the text that was there, and must not be reported as success.
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  local hub = require("media.hub.text")
  local output = require("media.output")
  local real_open = io.open

  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")

  local transcript = { engine = "fake", segments = { { s = 0, e = 1, text = "new" } } }
  local ocr = { kind = "image", text = "new", tool = "fake" }

  local ok, err = pcall(function()
    local full = false
    -- the real `open` (which empties the file), and a disk with no room for what follows
    io.open = function(path, mode)
      local fd, e = real_open(path, mode)
      if not (full and fd and mode == "w") then return fd, e end
      return {
        write = function()
          return nil, "No space left on device"
        end,
        close = function()
          return fd:close()
        end,
      }
    end

    local function read(path)
      local fd = assert(real_open(path, "r"))
      local text = fd:read("*a")
      fd:close()
      return text
    end

    for _, case in ipairs({
      {
        file = "talk.mkv",
        result = { transcript = transcript },
        mode = "sidecar",
        ext = ".transcript.md",
      },
      { file = "talk.mkv", result = { transcript = transcript }, mode = "srt", ext = ".srt" },
      { file = "talk.mkv", result = { transcript = transcript }, mode = "vtt", ext = ".vtt" },
      { file = "page.png", result = ocr, mode = "sidecar", ext = ".ocr.md" },
    }) do
      local path = dir .. "/" .. case.file
      local text = path .. case.ext
      vim.fn.writefile({ "corrected by hand" }, text)

      full = true
      local wrote, why = hub.deliver(path, case.result, case.mode)
      full = false
      H.eq(
        read(text),
        "corrected by hand\n",
        case.ext .. ": the text that was there is still there"
      )
      H.eq(wrote, false, case.ext .. ": a failed write is a failure")
      H.match(why, "No space left", case.ext)

      H.eq(hub.deliver(path, case.result, case.mode), true, case.ext)
      H.match(read(text), "new", case.ext .. ": with room, the new text is written")
    end
    H.eq(#vim.fn.readdir(dir), 4, "nothing else is left in the folder")

    -- a write-protected text is refused as before, and a writable one in a protected folder is written
    local uv = vim.uv
    vim.fn.writefile({ "protected" }, dir .. "/c.mkv.srt")
    uv.fs_chmod(dir .. "/c.mkv.srt", 256) -- r--------
    H.eq((output.deliver(dir .. "/c.mkv", transcript, "srt")), false)
    H.eq(read(dir .. "/c.mkv.srt"), "protected\n")
    vim.fn.mkdir(dir .. "/ro", "p")
    vim.fn.writefile({ "old" }, dir .. "/ro/d.mkv.srt")
    uv.fs_chmod(dir .. "/ro", 320) -- r-x------
    local wrote = output.deliver(dir .. "/ro/d.mkv", transcript, "srt")
    uv.fs_chmod(dir .. "/ro", 448) -- rwx------
    H.eq(wrote, true)
    H.match(read(dir .. "/ro/d.mkv.srt"), "new")

    -- a sidecar kept elsewhere through a link stays a link
    vim.fn.mkdir(dir .. "/notes", "p")
    vim.fn.writefile({ "old" }, dir .. "/notes/b.md")
    uv.fs_symlink(dir .. "/notes/b.md", dir .. "/b.mkv.transcript.md")
    H.eq(output.deliver(dir .. "/b.mkv", transcript, "sidecar"), true)
    H.eq(uv.fs_lstat(dir .. "/b.mkv.transcript.md").type, "link")
    H.match(read(dir .. "/notes/b.md"), "new")
  end)

  io.open = real_open
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
