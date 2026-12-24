-- A run of frames that is used every day outlives the trim by age as a whole. Only frame 1 is looked up in
-- the cache, so only frame 1 was kept young: after `max_age_days` the trim took the others, and from then
-- on the run was one frame long, for as long as somebody kept using it.
--
-- Nothing is rendered: the run is in the cache already.
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  local bin = require("media.core.bin")
  local cache = require("media.core.cache")
  local config = require("media.config")
  local frames = require("media.core.frames")
  local probe = require("media.core.probe")
  local uv = vim.uv
  local real = { find = bin.find, probe = probe.probe }

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/cache", "p")
  config.setup({ cache = { dir = dir .. "/cache" } })
  bin.find = function(name)
    return name
  end
  probe.probe = function(_, callback)
    callback({ has_video = true, duration = 60 }, nil)
  end

  local ok, err = pcall(function()
    local film = dir .. "/film.mkv"
    vim.fn.writefile({ "x" }, film)
    local opts = { count = 3, fps = 1, width = 100, from = 0 }
    local base = assert(cache.file("frames", film, { "0", 3, 1, 100 }))
    local _, outs = frames.outputs(base, 3)
    local now = os.time()
    for _, out in ipairs(outs) do
      vim.fn.writefile({ "png" }, out)
      uv.fs_utime(out, now - 20 * 86400, now - 20 * 86400)
    end

    local function ask()
      local got
      frames.frames(film, opts, function(pngs, e)
        got = pngs or e
      end)
      vim.wait(1000, function()
        return got ~= nil
      end, 5)
      return got
    end
    H.eq(#ask(), 3, "the run is answered from the cache")

    -- twenty days later, with a limit of thirty
    local trimmed
    cache.prune({ now = now + 20 * 86400, limits = { max_age_days = 30 } }, function(result)
      trimmed = result
    end)
    vim.wait(1000, function()
      return trimmed ~= nil
    end, 5)
    H.eq(trimmed.skipped, nil, "the trim ran")
    H.eq(#ask(), 3, "a run that was used in between is still whole")
  end)

  bin.find, probe.probe = real.find, real.probe
  config.setup({})
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
