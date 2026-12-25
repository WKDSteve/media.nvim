-- Feature media.resume (TESTS/sheets/features.lua): ffmpeg was not there, the editor is suspended, ffmpeg gets
-- installed, and after the way back media.nvim finds it. "Not installed" is a PATH without its folder, "installed" the
-- PATH of this machine again; the places a package manager uses beside the PATH are left out for the sheet.
return {
  id = "media.suspend-install",
  feature = "media.resume",
  title = "ffmpeg installed while the editor was suspended is found after it comes back",
  engine = "rpc",
  sizes = { { rows = 40, cols = 120 } },
  requires = {
    {
      lua = [[vim.fn.executable("ffmpeg") == 1 and vim.fn.executable("ffprobe") == 1]],
      reason = "ffmpeg and ffprobe are not installed",
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua")
        _G.boot()
        require("media.core.bin").candidates = function() return {} end
        _G.path = vim.env.PATH
        vim.fn.mkdir(_G.dir .. "/empty", "p")
        vim.env.PATH = _G.dir .. "/empty"
        require("media.core.bin").reset()
        require("lib.nvim.cross.executable").clear()
        _G.suspended, _G.resumed = 0, 0
        vim.api.nvim_create_autocmd("VimSuspend", { callback = function() _G.suspended = _G.suspended + 1 end })
        vim.api.nvim_create_autocmd("VimResume", { callback = function() _G.resumed = _G.resumed + 1 end })]],
      timeout = 30000,
      note = "the test video as the current buffer, no ffmpeg on the PATH",
    },
    { keys = ":Media probe<CR>", note = ":Media probe" },
    {
      wait = [[_G.noted("ffprobe not found")]],
      timeout = 10000,
      note = "it says that ffprobe is missing",
    },
    { lua = [[vim.env.PATH = _G.path _G.forget()]], note = "ffmpeg is installed" },
    { keys = ":Media probe<CR>", note = ":Media probe without a suspend" },
    {
      wait = [[_G.noted("ffprobe not found")]],
      timeout = 10000,
      note = "the answer of before still holds",
    },
    { lua = [[_G.forget()]], note = "the messages are forgotten" },
    { input = ":suspend<CR>", note = ":suspend, as <C-z> does" },
    { wait = [[_G.suspended == 1]], timeout = 10000, note = "Neovim says so" },
    { steady = 300, note = "it waits" },
    { input = "l", note = "a key: the editor is back" },
    { wait = [[_G.resumed == 1]], timeout = 10000, note = "Neovim says so once" },
    { keys = ":Media probe<CR>", note = ":Media probe" },
    {
      wait = [[_G.floattext():find("320x240", 1, true) or _G.noted("not found")]],
      timeout = 10000,
      note = "it has answered",
    },
    { expect = [[_G.eq(_G.noted("not found"), false)]], note = "ffprobe was found" },
    {
      expect = [[_G.floattext():find("codec", 1, true) ~= nil]],
      note = "the record of the video is shown",
    },
  },
}
