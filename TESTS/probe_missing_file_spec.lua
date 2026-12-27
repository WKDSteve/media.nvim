-- What the probe says when it cannot start: the file comes before the tool, so a machine without ffmpeg still hears
-- that a path is wrong.

---@param H table
return function(H)
  local probe = require("media.core.probe")
  local bin = package.loaded["media.core.bin"]
  package.loaded["media.core.bin"] = {
    find = function()
      return nil
    end,
  }

  ---@param path string
  ---@return string
  local function refusal(path)
    local got
    probe.probe(path, function(_, err)
      got = err
    end)
    vim.wait(2000, function()
      return got ~= nil
    end, 5)
    return got or "no answer"
  end

  local ok, err = pcall(function()
    local missing = vim.fn.tempname() .. ".mp4"
    H.eq(refusal(missing), "no such file: " .. missing, "a missing file is named, ffprobe or not")

    local here = vim.fn.tempname() .. ".mp4"
    vim.fn.writefile({ "x" }, here)
    H.ok(refusal(here):find("ffprobe not found", 1, true), "a file that is there asks for the tool")
    H.ok(
      refusal("https://example.org/a.mp4"):find("ffprobe not found", 1, true),
      "an address is not reported as a missing file"
    )
    vim.fn.delete(here)
  end)

  package.loaded["media.core.bin"] = bin
  if not ok then error(err, 0) end
end
