-- A file name may hold a line break. One such recording must not keep the whole dashboard from opening, nor
-- its own description from being shown.

---@param H table
return function(H)
  local dashboard = require("media.hub.dashboard")
  local ui = require("media.ui")

  local entries = {
    { path = "/v/a.mkv", name = "a.mkv", kind = "video", status = "missing" },
    { path = "/v/two\nlines.mkv", name = "two\nlines.mkv", kind = "video", status = "missing" },
  }
  local buf = vim.api.nvim_create_buf(false, true)
  local ok, err = pcall(function()
    local rows = dashboard.rows(entries)
    H.eq(#rows, 2, "a row per file")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, rows)
    H.match(rows[2], "lines%.mkv")

    local lines = ui.describe({ path = entries[2].path })
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  end)
  vim.api.nvim_buf_delete(buf, { force = true })
  if not ok then error(err, 0) end
end
