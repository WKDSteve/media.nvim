-- "Open the existing text" and "Open the source file" on a name with $NAME in it. On Windows `fnameescape` does not
-- escape the `$` (Neovim's ex_getln.c, PATH_ESC_CHARS), and `:edit` then opens the expanded name: played here.

---@param H table
return function(H)
  local dashboard = require("media.hub.dashboard")
  local scan = require("media.hub.scan")

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  ---@param name string
  local function write(name)
    vim.fn.writefile({ name }, dir .. "/" .. name)
  end

  local fnameescape = vim.fn.fnameescape
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.fn.fnameescape = function(path)
    return (fnameescape(path):gsub("\\%$", "$"))
  end
  vim.env.MEDIA_SPEC_NAME = "elsewhere"

  local ok, err = pcall(function()
    for _, name in ipairs({ "$MEDIA_SPEC_NAME a.mkv", "$MEDIA_SPEC_NAME b.mkv" }) do
      write(name)
    end
    write("$MEDIA_SPEC_NAME a.mkv.transcript.md")
    write("$MEDIA_SPEC_NAME b.mkv.transcript.EN.md")

    local rows = {}
    for _, entry in ipairs(assert(scan.scan("path", dir))) do
      rows[entry.name] = entry
    end

    for _, case in ipairs({
      { "$MEDIA_SPEC_NAME a.mkv", "open_text", "$MEDIA_SPEC_NAME a.mkv.transcript.md" },
      { "$MEDIA_SPEC_NAME b.mkv", "open_text", "$MEDIA_SPEC_NAME b.mkv.transcript.EN.md" },
      { "$MEDIA_SPEC_NAME a.mkv", "open_source", "$MEDIA_SPEC_NAME a.mkv" },
    }) do
      vim.cmd.enew()
      dashboard.navigate(rows[case[1]], case[2])
      H.eq(vim.fs.basename(vim.api.nvim_buf_get_name(0)), case[3])
      H.eq(vim.api.nvim_buf_get_lines(0, 0, 1, false)[1], case[3], "with what is in it")
      H.eq(vim.bo.buflisted, true)
    end
  end)

  vim.fn.fnameescape = fnameescape
  vim.env.MEDIA_SPEC_NAME = nil
  vim.cmd.enew()
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
