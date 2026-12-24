-- TESTS/text_write_replace_spec.lua -- media.util.write where a rename is not the way: the file is open elsewhere
-- (Windows refuses the rename), or it has a second name.

return function(H)
  local write = require("media.util.write").write
  local uv = vim.uv
  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")

  -- the rename is refused as Windows does it
  local path = dir .. "/a.transcript.md"
  vim.fn.writefile({ "old" }, path)
  local real = uv.fs_rename
  uv.fs_rename = function()
    return nil, "EPERM: operation not permitted", "EPERM"
  end
  local ok, err = write(path, "new\n")
  uv.fs_rename = real
  H.eq(ok, true, "written all the same: " .. tostring(err))
  H.eq(table.concat(vim.fn.readfile(path), "\n"), "new", "the new text is there")
  H.eq(#vim.fn.readdir(dir), 1, "nothing is left beside it")

  -- both names of a hard link show the new text
  local first, second = dir .. "/b.srt", dir .. "/c.srt"
  vim.fn.writefile({ "old" }, first)
  if uv.fs_link(first, second) then
    H.eq(write(first, "new\n"), true, "a linked file is written")
    H.eq(
      table.concat(vim.fn.readfile(second), "\n"),
      "new",
      "its other name has the new text as well"
    )
  end
  vim.fn.delete(dir, "rf")
end
