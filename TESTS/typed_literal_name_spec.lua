-- A typed path that exists under exactly this name is that file: `$NAME` and `%NAME%` in it are no variables, also
-- when a variable of that name is set.

---@param H table
return function(H)
  local usrcmds = require("media.bindings.usrcmds")

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local cwd = vim.fn.getcwd()
  vim.env.MEDIA_SPEC_TYPED = "elsewhere"

  local ok, err = pcall(function()
    vim.cmd.cd(vim.fn.fnameescape(dir))
    for _, name in ipairs({ "$MEDIA_SPEC_TYPED.mp4", "%MEDIA_SPEC_TYPED%.mp4" }) do
      vim.fn.writefile({ name }, dir .. "/" .. name)
      H.eq(usrcmds.resolve_path(name), name, "the file of this name")
      H.eq(usrcmds.resolve_path(dir .. "/" .. name), dir .. "/" .. name, "and with its folder")
    end
    H.eq(
      usrcmds.resolve_path("$MEDIA_SPEC_TYPED/none.mp4"),
      "elsewhere/none.mp4",
      "no such file: a variable"
    )
  end)

  vim.cmd.cd(vim.fn.fnameescape(cwd))
  vim.env.MEDIA_SPEC_TYPED = nil
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
