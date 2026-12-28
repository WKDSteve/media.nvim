-- A relative file name that looks like an option or a protocol must reach ffmpeg/ffprobe as a file.
---@diagnostic disable: need-check-nil

---@param H table
return function(H)
  local specs = {
    normalize = function(path)
      local argv =
        require("media.core.normalize").args({ ffmpeg = "ffmpeg", path = path, out = "o.wav" })
      return argv[H.index_of(argv, "-i") + 1]
    end,
    frame = function(path)
      local argv = require("media.core.frame").args({
        ffmpeg = "ffmpeg",
        path = path,
        out = "o.png",
        width = 10,
      })
      return argv[H.index_of(argv, "-i") + 1]
    end,
  }
  for name, input in pairs(specs) do
    H.eq(input("-take.wav"), "./-take.wav", name .. ": not an option")
    H.eq(input("2026-12-28T10:30.mp4"), "./2026-12-28T10:30.mp4", name .. ": not a protocol")
    H.eq(input("concat:a.mp4"), "./concat:a.mp4", name)
    H.eq(input("/tmp/10:30.mp4"), "/tmp/10:30.mp4", name .. ": an absolute path stays")
    H.eq(input([[C:\\v\\a.mp4]]), [[C:\\v\\a.mp4]], name .. ": a drive is no protocol")
    H.eq(input("talk 10:30.mp4"), "talk 10:30.mp4", name)
  end
end
