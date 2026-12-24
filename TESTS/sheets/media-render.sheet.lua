-- Live check: the stills (`:Media frame`, `:Media sheet`) and the four global keys on a real video
-- (task media.nvim/testblatt-bindings-checkliste). The picture viewer and the external player are replaced
-- by recorders, so the check is that the right file is handed over.
return {
  id = "media.render",
  title = ":Media frame and sheet, and the keys <leader>Mp Mf Ms Mo",
  task = "media.nvim/testblatt-bindings-checkliste",
  feature = "media.stills",
  sizes = { { rows = 40, cols = 120 } },
  -- the system opener of lib.nvim, for the last step (`_G.opened()` in _helpers.lua)
  fakes = { "explorer", "rundll32", "xdg-open", "open" },
  requires = {
    {
      lua = [[vim.fn.executable("ffmpeg") == 1 and vim.fn.executable("ffprobe") == 1]],
      reason = "ffmpeg and ffprobe are not installed",
    },
  },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/sheets/_helpers.lua"); _G.boot()]],
      -- ffmpeg makes a video in this call: seconds on a loaded machine, more than the RPC limit of 10 s
      timeout = 30000,
    },
    { keys = ":Media frame at=1 width=200<CR>" },
    {
      wait = [[_G.shown ~= nil]],
      timeout = 15000,
      note = "frame renders a still and hands it to the viewer",
    },
    {
      expect = [[_G.shown:match("%.png$") ~= nil and vim.fn.filereadable(_G.shown) == 1]],
      note = "a PNG that exists",
    },
    { expect = [[_G.noted("rendering frame")]], note = "and it said it was rendering" },
    { lua = [[_G.forget()]] },
    { keys = ":Media sheet rows=2 cols=2 width=400<CR>" },
    { wait = [[_G.shown ~= nil]], timeout = 20000, note = "sheet renders a contact sheet" },
    { expect = [[_G.shown:match("%.png$") ~= nil and vim.fn.filereadable(_G.shown) == 1]] },
    { lua = [[_G.forget()]] },
    { keys = [[\Mf]] },
    {
      wait = [[_G.shown ~= nil]],
      timeout = 15000,
      note = "<leader>Mf is :Media frame on the buffer's file",
    },
    { lua = [[_G.forget()]] },
    { keys = [[\Ms]] },
    { wait = [[_G.shown ~= nil]], timeout = 20000, note = "<leader>Ms is :Media sheet" },
    { lua = [[_G.forget()]] },
    { keys = [[\Mo]] },
    {
      -- by its real path: on macOS the temp folder is /var/..., a link to /private/var/..., and the plugin hands over
      -- the resolved one
      expect = [[_G.played ~= nil and vim.uv.fs_realpath(_G.played) == vim.uv.fs_realpath(_G.video)]],
      note = "<leader>Mo hands the file to the player",
    },
    { keys = [[\Mp]] },
    {
      wait = [[_G.floattext():find("320x240", 1, true)]],
      timeout = 10000,
      note = "<leader>Mp describes the file",
    },
    { keys = "q" },

    -- without images.nvim the still goes to the system's picture viewer (lib.nvim's open_default)
    {
      lua = [[_G.forget(); package.loaded["media.ui"].show_image = _G.real_show_image; _G.opener_bare_name()]],
      note = "the real viewer chain now; images.nvim is not installed here",
    },
    { keys = ":Media frame at=2 width=200<CR>" },
    {
      wait = [[#_G.opened() == 1]],
      timeout = 15000,
      note = "the system opener is started once",
    },
    {
      expect = [[_G.opened()[1].argv[#_G.opened()[1].argv]:match("%.png$") ~= nil]],
      note = "with the rendered PNG",
    },
  },
  judge = { "the poster frame and the contact sheet look right (not black, in the right order)" },
  manual = {
    "<leader>Mo really starts the configured external player",
    "Without images.nvim, :Media frame opens the still in the system's picture viewer",
  },
}
