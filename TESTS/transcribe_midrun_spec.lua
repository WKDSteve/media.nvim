-- A transcription runs for minutes, and the recording may be written again in the meantime: the text of the
-- old version must not be kept as that of the new one.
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

  local started, answer = 0, nil
  normalize.normalize = function(_, callback)
    vim.schedule(function()
      callback("/tmp/a.wav", nil)
    end)
    return { cancel = function() end }
  end
  resolver.resolve = function()
    return {
      id = "fake",
      transcribe = function(_, _, callback)
        started = started + 1
        answer = callback
        return { cancel = function() end }
      end,
    }
  end

  local function transcript(text)
    return { engine = "fake", segments = { { s = 0, e = 1, text = text } }, text = text }
  end

  local ok, err = pcall(function()
    local film = dir .. "/talk.mkv"
    vim.fn.writefile({ "x" }, film)
    vim.uv.fs_utime(film, 1000000, 1000000)

    local function ask(opts)
      local got = {}
      got.handle = dispatcher.transcribe(film, opts or {}, function(t)
        got.text = t and t.text
      end)
      return got
    end
    local function until_started(n)
      vim.wait(500, function()
        return started >= n
      end, 5)
      return started
    end

    -- the recording is written again while the engine works on the old one
    local first = ask()
    H.eq(until_started(1), 1, "the engine runs")
    vim.uv.fs_utime(film, 2000000, 2000000)
    answer(transcript("old take"), nil)
    vim.wait(500, function()
      return first.text ~= nil and #vim.fn.glob(dir .. "/cache/*.json", true, true) > 0
    end, 5)
    H.eq(first.text, "old take")

    local second = ask()
    H.eq(
      until_started(2),
      2,
      "the new take is transcribed, not answered with the text of the old one"
    )
    answer(transcript("new take"), nil)
    vim.wait(500, function()
      return second.text ~= nil
    end, 5)
    H.eq(second.text, "new take")
  end)

  normalize.normalize, resolver.resolve = real.normalize, real.resolve
  config.setup({})
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
