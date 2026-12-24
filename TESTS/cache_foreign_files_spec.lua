-- `:Media cache clear` in a folder that is not the cache's alone: `cache.dir` is a setting, and a user who
-- points it at a folder with pictures of their own must not lose them. The automatic trim already keeps to
-- the names this cache writes; the command has to do the same.

---@param H table
return function(H)
  local cache = require("media.core.cache")
  local config = require("media.config")

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  config.setup({ cache = { dir = dir } })

  local ok, err = pcall(function()
    local key = cache.key("frame", "/v/a.mkv", 1, {})
    local ours = {
      key .. ".png",
      key .. ".wav",
      key .. ".json",
      key .. "-002.png",
      key .. ".tmp-4711.png",
    }
    local theirs = { "holiday.png", "package.json", "song.wav", "notes.tmp-1.md" }
    for _, name in ipairs(vim.list_extend(vim.deepcopy(ours), theirs)) do
      vim.fn.writefile({ "x" }, dir .. "/" .. name)
    end

    H.eq(cache.clear(), #ours, "every file of the cache is removed")
    for _, name in ipairs(ours) do
      H.eq(vim.fn.filereadable(dir .. "/" .. name), 0, name .. " is gone")
    end
    for _, name in ipairs(theirs) do
      H.eq(vim.fn.filereadable(dir .. "/" .. name), 1, name .. " is the user's and stays")
    end
  end)

  config.setup({})
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
