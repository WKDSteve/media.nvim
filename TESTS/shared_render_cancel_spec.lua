-- Two callers share one ffmpeg run (one recording transcribed in two languages, two windows on one run of
-- frames). The one that gives up must not take the run from the other, and a caller that asks again right
-- after giving up must not be handed the end of the run it has just stopped.
--
-- `vim.system` is a stand-in: a process that ends when it is killed or when the spec says so.
---@diagnostic disable: need-check-nil, duplicate-set-field

---@param H table
return function(H)
  local bin = require("media.core.bin")
  local config = require("media.config")
  local frames = require("media.core.frames")
  local normalize = require("media.core.normalize")
  local probe = require("media.core.probe")
  local proc = require("media.core.proc")
  local real = { find = bin.find, probe = probe.probe, system = vim.system, stop = proc.stop }

  local dir = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(dir .. "/cache", "p")
  config.setup({ cache = { dir = dir .. "/cache" } })
  bin.find = function(name)
    return name
  end
  probe.probe = function(_, callback)
    callback({ has_video = true, has_audio = true, duration = 60 }, nil)
  end

  ---@type table[]
  local runs = {}
  vim.system = function(argv, _, on_exit)
    local run = { killed = false }
    function run.finish()
      -- the output is the last argument; a run of frames names a pattern
      vim.fn.writefile({ "x" }, (argv[#argv]:gsub("%%03d", "001")))
      on_exit({ code = 0, signal = 0 })
    end
    function run.die()
      on_exit({ code = 0, signal = 15 })
    end
    runs[#runs + 1] = run
    return run
  end
  proc.stop = function(run)
    run.killed = true
  end

  local ok, err = pcall(function()
    for i, case in ipairs({
      {
        name = "normalize",
        ask = function(film, callback)
          return normalize.normalize(film, callback)
        end,
      },
      {
        name = "frames",
        ask = function(film, callback)
          return frames.frames(film, { count = 1, fps = 1, width = 10, from = 0 }, callback)
        end,
      },
    }) do
      local film = ("%s/film%d.mkv"):format(dir, i)
      vim.fn.writefile({ "x" }, film)
      local got = {}
      local function caller(name)
        return function(value, e)
          got[name] = value and "answer" or e
        end
      end
      local function settle()
        vim.wait(30)
      end

      -- the caller that started the run gives up, the other one still waits
      runs = {}
      local first = case.ask(film, caller("first"))
      local second = case.ask(film, caller("second"))
      H.eq(#runs, 1, case.name .. ": one run for both")
      first.cancel()
      H.eq(runs[1].killed, false, case.name .. ": the run goes on for the other caller")
      -- and once that one gives up too, nobody wants it
      second.cancel()
      H.eq(runs[1].killed, true, case.name .. ": the last one to leave stops it")

      -- asked again before the stopped process is gone
      case.ask(film, caller("third"))
      runs[1].die()
      settle()
      H.eq(got.third, nil, case.name .. ": the end of the stopped run is not the answer")
      H.eq(#runs, 2, case.name .. ": it is run again")
      runs[2].finish()
      settle()
      H.eq(got.third, "answer", case.name)
      H.eq(got.first, nil, case.name .. ": who gave up hears nothing")
      H.eq(got.second, nil, case.name)
    end
  end)

  bin.find, probe.probe, vim.system, proc.stop = real.find, real.probe, real.system, real.stop
  config.setup({})
  vim.fn.delete(dir, "rf")
  if not ok then error(err, 0) end
end
