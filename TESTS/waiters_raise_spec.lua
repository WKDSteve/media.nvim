-- One output, several callers: a callback that raises must not keep the answer from the others. A batch
-- waits for its callback to go on to the next file, so one that never came stopped it for good.
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  local bin = require("media.core.bin")
  local cache = require("media.core.cache")
  local dispatcher = require("media.core.dispatcher")
  local normalize = require("media.core.normalize")
  local probe = require("media.core.probe")
  local resolver = require("media.core.resolver")
  local real = {
    find = bin.find,
    normalize = normalize.normalize,
    resolve = resolver.resolve,
    schedule = vim.schedule,
    system = vim.system,
  }

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  local said = {}

  --- Two callers of one output, the first of which raises: is the second told?
  ---@param ask fun(callback: fun(value: any))
  ---@return integer
  local function answered(ask)
    local got = 0
    ask(function()
      error("the first caller raises")
    end)
    ask(function()
      got = got + 1
    end)
    vim.wait(300, function()
      return got > 0
    end, 5)
    return got
  end

  -- an error in a scheduled function ends up in `:messages`; here it is collected instead
  vim.schedule = function(fn)
    return real.schedule(function()
      local fine, e = pcall(fn)
      if not fine then said[#said + 1] = tostring(e) end
    end)
  end

  local ok, err = pcall(function()
    local out = dir .. "/still.png"
    local n = answered(function(callback)
      cache.ensure(out, function(done, tmp)
        vim.fn.writefile({ "png" }, tmp)
        real.schedule(done)
      end, callback)
    end)
    H.eq(n, 1, "cache.ensure: the second caller is told")
    H.eq(#said, 1, "and the error of the first is not swallowed")

    local film = dir .. "/film.mkv"
    vim.fn.writefile({ "x" }, film)
    bin.find = function(name)
      return name
    end
    vim.system = function(_, _, on_exit)
      real.schedule(function()
        on_exit({ code = 0, signal = 0, stdout = vim.json.encode(H.ffprobe_video()) })
      end)
      return {}
    end
    n = answered(function(callback)
      probe.probe(film, callback)
    end)
    H.eq(n, 1, "probe.probe: the second caller is told")
    H.eq(#said, 2)

    normalize.normalize = function(_, callback)
      real.schedule(function()
        callback("/tmp/a.wav", nil)
      end)
      return { cancel = function() end }
    end
    resolver.resolve = function()
      return {
        id = "fake",
        transcribe = function(_, _, callback)
          callback({ engine = "fake", segments = {}, text = "" }, nil)
          return { cancel = function() end }
        end,
      }
    end
    n = answered(function(callback)
      dispatcher.transcribe(film, { cache = false }, callback)
    end)
    H.eq(n, 1, "transcribe: the second caller is told")
    H.eq(#said, 3)
  end)

  vim.schedule, vim.system = real.schedule, real.system
  bin.find, normalize.normalize, resolver.resolve = real.find, real.normalize, real.resolve
  probe.clear()
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
