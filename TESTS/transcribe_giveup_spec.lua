-- A caller may give up at the very moment it is told about the next step of a transcription. That step must
-- not start then: an engine that runs for minutes for nobody, with nothing left that could stop it.
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  local config = require("media.config")
  local dispatcher = require("media.core.dispatcher")
  local normalize = require("media.core.normalize")
  local resolver = require("media.core.resolver")
  local real = { normalize = normalize.normalize, resolve = resolver.resolve }

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/cache", "p")
  config.setup({ cache = { dir = dir .. "/cache" } })

  local started = 0
  normalize.normalize = function(_, callback)
    vim.schedule(function()
      callback("/tmp/a.wav", nil)
    end)
    return { cancel = function() end }
  end
  resolver.resolve = function()
    return {
      id = "fake",
      transcribe = function()
        started = started + 1
        return { cancel = function() end }
      end,
    }
  end

  local ok, err = pcall(function()
    local film = dir .. "/talk.mkv"
    vim.fn.writefile({ "x" }, film)

    for _, phase in ipairs({ "normalize", "transcribe" }) do
      for _, cached in ipairs({ true, false }) do
        started = 0
        local handle
        handle = dispatcher.transcribe(film, {
          cache = cached,
          on_phase = function(info)
            -- without the cache the first step is announced before there is a handle to cancel
            if info.phase == phase and handle then handle.cancel() end
          end,
        }, function() end)
        vim.wait(80)
        local expected = (phase == "normalize" and not cached) and 1 or 0
        H.eq(started, expected, ("given up at %q, cache %s"):format(phase, tostring(cached)))
        handle.cancel()
      end
    end
  end)

  normalize.normalize, resolver.resolve = real.normalize, real.resolve
  config.setup({})
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
