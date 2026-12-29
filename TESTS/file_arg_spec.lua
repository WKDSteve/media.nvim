-- A file name that ffmpeg or ffprobe would read as an option or a protocol reaches them as a file.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local file_arg = require("media.util.file_arg")

  for name, wanted in pairs({
    ["-take.wav"] = "./-take.wav",
    ["-"] = "./-",
    ["2026-12-28T10:30.mp4"] = "./2026-12-28T10:30.mp4",
    ["concat:a.mp4"] = "./concat:a.mp4",
    ["subfile,,start,0,,:a.mp4"] = "./subfile,,start,0,,:a.mp4",
    ["take.wav"] = "take.wav",
    ["./-take.wav"] = "./-take.wav",
    ["dir/-take.wav"] = "dir/-take.wav",
    ["dir/10:30.mp4"] = "dir/10:30.mp4",
    ["/tmp/-take.wav"] = "/tmp/-take.wav",
    ["http://host/a.mp4"] = "http://host/a.mp4",
  }) do
    H.eq(file_arg(name, false), wanted, name)
    H.eq(file_arg(name, true), wanted, name .. " on Windows")
  end
  H.eq(file_arg("C:/clips/a.mp4", true), "C:/clips/a.mp4", "a drive on Windows")
  H.eq(file_arg("C:a.mp4", false), "./C:a.mp4", "a name elsewhere")

  -- Every argv takes the name that way, whoever called: the commands are not the only way in.
  local spec = {
    ffmpeg = "ffmpeg",
    path = "-take.wav",
    out = "/tmp/out.png",
    pattern = "/tmp/%03d.png",
    count = 1,
    fps = 1,
    width = 80,
    height = 20,
    cols = 1,
    rows = 1,
    margin = 0,
    duration = 1,
    mode = "wave",
  }
  for _, name in ipairs({ "frame", "frames", "normalize", "sheet", "waveform" }) do
    local argv = require("media.core." .. name).args(spec)
    H.eq(argv[H.index_of(argv, "-i") + 1], "./-take.wav", name)
  end

  -- ffprobe has no `-i` in front of its file. The program is a double: what counts is the argv.
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "x" }, dir .. "/-take.wav")
  local cwd = vim.fn.getcwd()
  local bin, system = require("media.core.bin"), vim.system
  local find, seen = bin.find, nil
  local ok, err = pcall(function()
    vim.cmd.cd(vim.fn.fnameescape(dir))
    bin.find = function()
      return "ffprobe"
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.system = function(argv, _, on_exit)
      seen = argv
      on_exit({ code = 1, signal = 0, stdout = "", stderr = "stop" })
      return { kill = function() end }
    end
    require("media.core.probe").probe("-take.wav", function() end)
  end)
  bin.find = find
  vim.system = system
  vim.cmd.cd(vim.fn.fnameescape(cwd))
  vim.fn.delete(dir, "rf")
  H.ok(ok, tostring(err))
  H.ok(seen, "ffprobe was asked")
  H.eq(seen[#seen], "./-take.wav", "probe")
end
