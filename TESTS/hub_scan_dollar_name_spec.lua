-- The dashboard's folder may have a `$NAME` in its name: expanded, another folder is listed, and the texts its actions
-- write go there.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local scan = require("media.hub.scan")
  local cwd = vim.fn.getcwd()
  local base = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")))
    .. "/dollar"
  vim.env.MEDIA_SPEC_NAME = "elsewhere"
  local dir = base .. "/$MEDIA_SPEC_NAME"
  local bufnr

  local ok, err = pcall(function()
    for _, folder in ipairs({ dir, base .. "/elsewhere" }) do
      vim.fn.mkdir(folder, "p")
      assert(io.open(folder .. "/talk.mkv", "w")):close()
    end

    -- not nvim_set_current_dir, which expands the name itself
    assert(vim.uv.chdir(dir))
    H.eq(scan.root("cwd"), dir, "cwd")
    H.eq(scan.scan("cwd")[1].path, dir .. "/talk.mkv")
    H.eq(scan.root("path", "."), dir, "path=.")

    bufnr = vim.fn.bufadd(dir .. "/talk.mkv")
    vim.api.nvim_set_current_buf(bufnr)
    H.eq(scan.root("cfile"), dir, "cfile")

    -- a typed folder that is there under exactly this name is that one
    H.eq(scan.root("path", base .. "/$MEDIA_SPEC_NAME"), dir, "path=, the folder of this name")
    -- no folder of this name: a variable, expanded once
    H.eq(scan.root("path", base .. "/%MEDIA_SPEC_NAME%"), base .. "/elsewhere", "path=%NAME%")
  end)

  vim.api.nvim_set_current_dir(cwd)
  if bufnr then vim.api.nvim_buf_delete(bufnr, { force = true }) end
  vim.env.MEDIA_SPEC_NAME = nil
  vim.fn.delete(base, "rf")
  if not ok then error(err, 0) end
end
