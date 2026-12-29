# Contributing

## Layout

```
lua/media/
  init.lua              -- the public API; every other module is an implementation detail
  formats.lua           -- which extensions are claimed
  ui.lua                -- windows and strings; nothing another plugin consumes
  health.lua            -- :checkhealth media
  config/
    DEFAULTS.lua        -- every default, with the reasoning next to it
    init.lua            -- merge and hand out
  core/
    bin.lua             -- finding ffmpeg, ffprobe, mpv, whisper-cli, whisper
    probe.lua           -- ffprobe JSON -> one flat record
    frame.lua           -- one still
    frames.lua          -- a run of stills at a fixed rate -- the decode half of playback
    sheet.lua           -- a grid of stills
    waveform.lua        -- a waveform or spectrogram picture of the audio track
    audio.lua           -- an audio-only mpv, talked to over its JSON IPC
    player.lua          -- a real mpv window, opened on a file and owned by its caller
    cache.lua           -- the on-disk store, the request coalescing, and the render queue
    play.lua            -- the handoff to a real player
    proc.lua            -- stopping a spawned process -- which on Windows is not `kill`
    normalize.lua       -- any file with sound, reduced to 16 kHz mono WAV
    registry.lua        -- transcription engine registry
    resolver.lua        -- engine selection and fallback-chain resolution
    lang.lua            -- the lang= argument, normalized to a Whisper language code
    segments.lua        -- the timestamped transcript model, shared by every engine
    dispatcher.lua      -- probe -> normalize -> transcribe -> cache, behind one cancellable call
  engines/
    init.lua            -- loads and registers every built-in transcription engine
    whisper_cpp.lua     -- local transcription via whisper.cpp's `whisper-cli`
    whisper_cli.lua     -- what the two Python CLIs share: one run, one JSON file
    faster_whisper.lua  -- local transcription via faster-whisper's `whisper-ctranslate2`
    openai_whisper.lua  -- local transcription via OpenAI's `whisper` (PyTorch)
  output/
    init.lua            -- delivering a finished transcript: buffer | sidecar | srt | vtt
    overwrite.lua       -- the question before a file that is there is written over
    sidecar.lua         -- `<file>.transcript.md`, a translation `<file>.transcript.EN.md`
    srt.lua             -- SubRip; the comma in its timestamp is the classic trap
    vtt.lua             -- WebVTT; cue text is markup, unlike SubRip's
  hub/
    kinds.lua           -- image | pdf | audio | video | other, and the sidecar each would write
    scan.lua            -- cfile/cwd/path=<dir>, the walk, and missing | stale | ok | none
    text.lua            -- `:Media text` -- one verb, four kinds, every route a pcall
    dashboard.lua       -- the row format, the float, the keys and the batch
    actions.lua         -- what you can do to a row, and doing it to several at once
    transcripts.lua     -- which media files below a folder have a transcript
  integrations/
    menu.lua            -- the same actions on the right mouse button
    tree.lua            -- badge, preview and actions in a tree view
  util/
    file_arg.lua        -- a file name that ffmpeg, ffprobe or a player cannot read as an option or a protocol
    notify.lua          -- messages with the plugin's name
    waiters.lua         -- answering everyone who waits for one result
    write.lua           -- writing a text file
  bindings/
    init.lua            -- one entry point, idempotent
    keymaps.lua         -- the four keys
    usrcmds.lua         -- :Media and its routes
    autocmds.lua        -- VimResume, and a note about the one that is missing on purpose
  @types/init.lua       -- every alias, defined once
```

`core/` is the half other plugins consume. `ui.lua` and `bindings/` are the half
that exists so a person can use it directly — nothing in `core/` may require
either.

## Tests

```bash
bash scripts/test.sh                  # every spec under TESTS/
bash scripts/test.sh --file config    # only spec files whose name contains "config"
```

The specs run on [testing.nvim](https://github.com/WKDSteve/testing.nvim) with
the project's own `TESTS/harness.lua` (dialect `h`, see `.testing.lua`). The script
looks for testing.nvim and lib.nvim in `$TESTING_NVIM_DIR` / `$LIB_NVIM_DIR`,
`.deps/<name>`, a sibling checkout, and `stdpath('data')/lazy/<name>`, and fails
loudly (exit 1) when one is missing.

The unit specs need **no ffmpeg**. That is not a limitation but the design:
the decisions worth asserting — argument order, offset arithmetic, cache-key
separation, ffprobe's JSON shapes — are all pure functions, split out from the
processes that use them for exactly this reason. The exception is
`TESTS/sheets_spec.lua` (busted style), which runs the live test sheets in
`TESTS/sheets/` on a real video: they need ffmpeg and ffprobe and are reported
as skipped where those are missing (the CI legs install ffmpeg, and there such a
skip is red).
The `media.tree-*` sheets run the transcript badge and the three actions
(transcribe, play, contact sheet) on a media node of the **real own tree of
filetree.nvim**, from its context menu and from a key: the player is a recording
stand-in (`fakes`), the engine a stand-in that answers at once, ffmpeg the real
one. filetree.nvim and ui.nvim are looked up like a dependency
(`$FILETREE_NVIM_DIR` / `$UI_NVIM_DIR`, `.deps/<name>`, `../<name>`) but stay off
the runtimepath of the specs; the workflow checks both out below `.deps/`. What
stays for a person (real sound and picture, a real engine) is in the `manual`
lines of the sheets (`testing sheets report`).

The runner exits non-zero on any failure and prints which spec failed. Specs are
discovered by name (`*_spec.lua`) and every spec file runs in its own nvim
(`isolated = "file"` in `.testing.lua`), so the order does not matter and no spec
sees the `setup()` state of another. They run in discovery order (sorted by path).

### Live runs of a transcription engine

The specs drive every engine through a fake `vim.system`, which cannot catch
what only the real tool does (a JSON shape it never documented, a failure on
a stream nobody expected, a DLL it loads from PATH). A change to an engine is
done after one real run:

```bash
nvim --headless -u NONE -l scripts/live-transcribe.lua talk.m4a engine=faster_whisper lang=auto model=small
```

It prints each engine's availability and readiness (with the reason), what the
request resolves to, the phases as they start, and the transcript with its
engine, model, detected language, segment count and wall time; exit 1 on an
error. The cache is always off. Bin paths and `allow_download=true` are
`key=value` arguments too — see the script header. Never part of `test.sh`:
it needs the real tools and, the first time, a model download.

## Ground rules

- **A new external binary needs a reason no existing one covers.** ImageMagick,
  GStreamer and mpv can all produce a still; none can produce one ffmpeg cannot.
- **A pure function over a process wherever the decision is in the arguments.**
  `frame.args`, `sheet.args`, `probe.from_ffprobe`, `cache.key` and `ui.describe`
  are public for testability, not because a consumer needs them.
- **Every callback runs exactly once, and on the main loop.** A cache hit still
  goes through `vim.schedule` — a function that is sometimes synchronous is the
  harder contract to write against.
- **Optional dependencies degrade, they do not error.** lib.nvim missing costs
  tab completion; images.nvim missing costs an in-terminal draw. Neither costs
  the feature.
- **Comment what is not visible in the code.** Why `-ss` precedes `-i`, why cover
  art is not seeked, why the sheet has its own timeout. Not what the line does.

Run `stylua .` and `luacheck lua plugin TESTS` before opening a pull request —
CI gates on both, pinned to the versions in `.github/workflows/ci.yml`.
