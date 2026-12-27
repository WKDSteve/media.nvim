-- A configured player that is found and still does not start: `M.play` answers with an error, it does not raise.

---@param H table
return function(H)
  local play = require("media.core.play")
  local config = require("media.config")
  local real_system = vim.system

  local ok, err = pcall(function()
    config.setup({ player = "nvim" })
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.system = function()
      error("EACCES: permission denied (cmd): 'nvim'")
    end

    local called, played, why = pcall(play.play, "/tmp/clip.mp4")
    H.ok(called, "no raise: " .. tostring(played))
    H.eq(played, false)
    H.match(why, "could not start", "says that the player did not start")
    H.match(why, "EACCES", "and why")
  end)

  vim.system = real_system
  config.setup({})
  if not ok then error(err, 0) end
end
