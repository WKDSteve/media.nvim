-- A sidecar that is a link to a file kept elsewhere (a notes folder) stays a link: the new text is written
-- where the link points, and the link is not replaced by a file.

---@param H table
return function(H)
  local output = require("media.output")
  local uv = vim.uv

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/notes", "p")
  vim.fn.writefile({ "old" }, dir .. "/notes/b.md")
  local link = dir .. "/b.mkv.transcript.md"
  if not uv.fs_symlink(dir .. "/notes/b.md", link) then
    vim.fn.delete(dir, "rf")
    print("n/a  no right to make a symbolic link here")
    return
  end

  local ok, err = pcall(function()
    local transcript = { engine = "fake", segments = { { s = 0, e = 1, text = "new" } } }
    H.eq(output.deliver(dir .. "/b.mkv", transcript, "sidecar", { force = true }), true)
    H.eq(uv.fs_lstat(link).type, "link")
    H.match(table.concat(vim.fn.readfile(dir .. "/notes/b.md"), "\n"), "new")
  end)
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
