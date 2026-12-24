-- A process that died of a signal is a failure, not an empty success.
--
-- `vim.system` reports a process killed by a signal (a segfault, the kernel's
-- out-of-memory killer) as `code = 0` plus the signal. ffmpeg has written half
-- a file by then, and a render that only looked at the code put that half into
-- the cache, where every later request found it.
---@diagnostic disable: need-check-nil, missing-fields, duplicate-set-field

---@param H table
return function(H)
  local bin = require("media.core.bin")
  local probe = require("media.core.probe")
  local cache = require("media.core.cache")
  local config = require("media.config")
  local proc = require("media.core.proc")

  H.ok(proc.failed({ code = 1, signal = 0 }), "a non-zero code is a failure")
  H.ok(proc.failed({ code = 0, signal = 9 }), "a signal is a failure, whatever the code says")
  H.falsy(proc.failed({ code = 0, signal = 0 }), "neither is a success")
  H.falsy(proc.failed({ code = 0 }), "a result without a signal field is judged by its code")
  H.match(proc.exit_message("ffmpeg", 0, 9), "^ffmpeg was killed by signal 9 .*memory", "")
  H.eq(proc.exit_message("ffmpeg", 0, 11), "ffmpeg was killed by signal 11", "")
  H.eq(proc.exit_message("ffmpeg", 255, 15), "ffmpeg exited with 255", "a real code wins")

  local dir = vim.fn.tempname() .. "-media-killed"
  vim.fn.mkdir(dir, "p")
  local source = dir .. "/clip.mp4"
  vim.fn.writefile({ "x" }, source)

  local real = { find = bin.find, probe = probe.probe, system = vim.system }
  bin.find = function(name)
    return name
  end
  probe.probe = function(_, callback)
    callback({ has_video = true, has_audio = true, duration = 60 }, nil)
  end
  -- ffmpeg, killed half way: the last argument is the file it was writing.
  vim.system = function(argv, _, on_exit)
    vim.fn.writefile({ "half" }, (argv[#argv]:gsub("%%03d", "001")))
    on_exit({ code = 0, signal = 9, stdout = "", stderr = "" })
    return { pid = 0, kill = function() end }
  end

  local ok, err = pcall(function()
    config.setup({ cache = { dir = dir .. "/cache" } })
    for name, ask in pairs({
      frame = require("media.core.frame").frame,
      frames = require("media.core.frames").frames,
      sheet = require("media.core.sheet").sheet,
      waveform = require("media.core.waveform").waveform,
      wav = function(path, _, callback)
        return require("media.core.normalize").normalize(path, callback)
      end,
    }) do
      local answered, got, got_err = false, nil, nil
      ask(source, {}, function(out, e)
        answered, got, got_err = true, out, e
      end)
      vim.wait(2000, function()
        return answered
      end, 5)
      H.eq(got, nil, name .. ": nothing is handed out")
      H.match(got_err, "killed by signal 9", name .. ": the reason names the signal")
      H.eq(select(1, cache.stats()), 0, name .. ": nothing stays in the cache")
    end
  end)

  bin.find, probe.probe, vim.system = real.find, real.probe, real.system
  config.setup({})
  vim.fn.delete(dir, "rf")
  assert(ok, err)
end
