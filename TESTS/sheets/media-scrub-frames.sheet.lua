-- Live check: the media.nvim half of the still scrub of the live plan (section 5): a hover steps through a video in 10 %
-- steps and asks `media.frame` for each offset, after `media.prefetch` offered the next one. hover.nvim owns the paging
-- keys and the float (its own sheets), so this sheet checks what the plugin hands it, with ffmpeg for real on the test
-- video of _helpers.lua: a different picture for every step from the start to the end, no wrap at 0 %, the end clamped
-- instead of failing, and a prefetch that the real call finds on disk instead of rendering a second time.
return {
  id = "media.scrub-frames",
  feature = "media.stills",
  title = "media.frame hands a different still for every 10 % step, clamps the end, and a prefetch is found again",
  task = "media.nvim/abnahme-runde-media-nvim-im-echten-editor",
  sizes = { { rows = 40, cols = 120 } },
  requires = {
    {
      lua = [[vim.fn.executable("ffmpeg") == 1 and vim.fn.executable("ffprobe") == 1]],
      reason = "ffmpeg and ffprobe are not installed",
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua"); _G.boot()
      _G.stills = {}
      _G.errs = {}
      _G.step = function(i, at)
        require("media.core.frame").frame(_G.video, { at = at, width = 160 }, function(png, err)
          _G.stills[i] = png and { png = png, sum = vim.fn.sha256(table.concat(vim.fn.readfile(png, "b"), "\n")) } or false
          _G.errs[i] = err
        end)
      end]],
      timeout = 30000,
      note = "the test video, the real frame renderer",
    },

    -- the scrub: 0 %, 10 % ... 100 %, one still each
    {
      lua = [[for i = 0, 10 do _G.step(i, i * 10 .. "%") end]],
      note = "eleven steps of 10 %, start to end",
    },
    {
      wait = [[(function() for i = 0, 10 do if _G.stills[i] == nil then return false end end return true end)()]],
      timeout = 60000,
      note = "all eleven answered",
    },
    {
      expect = [[(function() for i = 0, 10 do if not _G.stills[i] or vim.fn.filereadable(_G.stills[i].png) ~= 1 then return false end end return true end)()]],
      note = "every step is a PNG that exists, the first (0 %, no wrap) and the last (100 %, clamped) too",
    },
    {
      expect = [[(function()
        local seen = {}
        for i = 0, 9 do
          if seen[_G.stills[i].sum] then return false end
          seen[_G.stills[i].sum] = true
        end
        return true
      end)()]],
      note = "the ten steps before the end are ten different pictures: the scrub really moves",
    },
    {
      expect = [[_G.stills[10].sum ~= _G.stills[0].sum]],
      note = "and the end is not the start again",
    },

    -- prefetch: the next step is offered while the reader looks at this one, with nobody listening
    {
      lua = [[_G.cache = vim.fs.dirname(_G.stills[0].png)
      _G.pngs = function()
        local out = {}
        for name in vim.fs.dir(_G.cache) do
          if name:find("%.png$") and not name:find(".tmp-", 1, true) then out[name] = true end
        end
        return out
      end
      _G.before = _G.pngs()
      _G.nbefore = vim.tbl_count(_G.before)
      require("media.core.frame").prefetch(_G.video, { at = "55%", width = 160 })]],
      note = "prefetch of the next step, no real call yet",
    },
    {
      wait = [[vim.tbl_count(_G.pngs()) == _G.nbefore + 1]],
      timeout = 30000,
      note = "the prefetch alone renders the file: one PNG more in the cache",
    },
    {
      lua = [[for name in pairs(_G.pngs()) do
        if not _G.before[name] then
          _G.pre = _G.cache .. "/" .. name
        end
      end
      _G.pre_stat = vim.uv.fs_stat(_G.pre)
      -- a second on, so that a render of the same file again would show in the mtime
      vim.wait(1100)]],
      note = "its path, size and mtime",
    },
    {
      expect = [[_G.pre_stat ~= nil and _G.pre_stat.size > 0]],
      note = "a real picture, not an empty file",
    },

    -- the real call for the same offset
    { lua = [[_G.step(11, "55%")]], note = "then the real call for the same offset" },
    { wait = [[_G.stills[11] ~= nil]], timeout = 30000 },
    {
      expect = [[_G.stills[11] ~= false and vim.uv.fs_realpath(_G.stills[11].png) == vim.uv.fs_realpath(_G.pre)]],
      note = "it answers with the very file the prefetch rendered",
    },
    {
      expect = [[(function()
        local now = vim.uv.fs_stat(_G.pre)
        return now.size == _G.pre_stat.size
          and now.mtime.sec == _G.pre_stat.mtime.sec
          and now.mtime.nsec == _G.pre_stat.mtime.nsec
      end)()]],
      note = "the file was not rendered again: same size, same mtime",
    },
    {
      expect = [[vim.tbl_count(_G.pngs()) == _G.nbefore + 1]],
      note = "and still one PNG more than before the prefetch, none twice",
    },
  },
  manual = {
    "In hover.nvim with the paging keys on test.mp4: the picture walks through the file in 10 % steps, the next step comes without a noticeable jump",
  },
}
