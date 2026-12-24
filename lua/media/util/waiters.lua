---@module 'media.util.waiters'
---@brief Hand one answer to everybody who waits for it.
---@description
--- Several callers share one render, one probe, one transcription. A callback that raises is that caller's
--- problem: the others still get the answer, and the error is reported as it would have been before.

local M = {}

--- Call every function in `list` with the same arguments, in order.
---@param list fun(...: any)[]
---@param ... any
---@return nil
function M.answer(list, ...)
  for _, cb in ipairs(list) do
    local ok, err = pcall(cb, ...)
    if not ok then vim.schedule(function()
      error(err, 0)
    end) end
  end
end

return M
