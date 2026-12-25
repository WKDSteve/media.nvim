# media.nvim — bindings cheatsheet

Everything this plugin binds, in one place.

## Keymaps

Bound globally by `setup()`. Each key acts on the path under the cursor
(`<cfile>`), falling back to the current buffer's own name.

| Key | Mode | Action |
| --- | --- | --- |
| `<leader>Mp` | n | describe the media file — duration, size, codecs, resolution |
| `<leader>Mf` | n | poster frame, rendered and shown |
| `<leader>Ms` | n | contact sheet of the whole file |
| `<leader>Mo` | n | play in an external player |

Change or disable individually:

```lua
require("media").setup({
  keymaps = {
    frame = "<leader>vf",   -- rebind
    sheet = false,          -- disable this one
    -- preset = false,      -- bind nothing at all
  },
})
```

`<leader>M` is the which-key group prefix, labelled `media`.

## Commands

One verb with routes, built through `lib.nvim`'s usercmd composer, so every
subcommand and every path argument completes with `<Tab>`.

| Command | Does |
| --- | --- |
| `:Media [path]` | describe the file (same as `probe`) |
| `:Media probe [path]` | describe the file |
| `:Media frame [path] [at=…] [width=…]` | render and show a poster frame |
| `:Media sheet [path] [rows=…] [cols=…] [width=…]` | render and show a contact sheet |
| `:Media waveform [path] [width=…] [height=…]` | render and show a waveform picture |
| `:Media spectrogram [path] [width=…] [height=…]` | render and show a spectrogram |
| `:Media dashboard [cfile\|cwd] [path=<dir>]` | one list across image/pdf/audio/video, and whether their text is missing, stale or fine |
| `:Media[!] text [path] [out=]` | anything to text — image → OCR, PDF → extract, audio/video → transcribe; asks before it writes over a file, `!` does not |
| `:Media[!] transcribe [path] [engine=] [lang=] [model=] [task=] [out=]` | speech to text — a buffer, a `.transcript.md` sidecar, or `.srt`/`.vtt` subtitles; asks before it writes over a file, `!` does not |
| `:Media engines` | list registered transcription engines and their availability |
| `:Media play [path]` | hand the file to an external player |
| `:Media window [path] [at=…] [screen=…]` | play in a real mpv window, from `at` |
| `:Media cache clear` | delete every rendered still, WAV and cached transcript |
| `:Media health` | `:checkhealth media` |

`at=` takes seconds (`at=27.5`), a percentage of the duration (`at=50%`) or a
timestamp ffmpeg understands (`at=00:01:23.5`).

Omitting `[path]` uses `<cfile>`, then the current buffer's name.

## Autocommands

Group `MediaNvim`.

| Event | Does |
| --- | --- |
| `VimResume` | forgets where ffmpeg and the configured `player` were (or were not) found, so installing one while Neovim is open takes effect |

Further groups, each only while it is needed:

| Group | Event | Does |
| --- | --- | --- |
| `MediaNvimPlayer` | `VimLeavePre` | stops mpv windows still open at exit; created with the first one |
| `media.tree.transcripts` | `User FiletreeChanged`, `User FileopsChanged` | scans the tree roots again |
| `media.tree.transcripts` | `User FiletreeFsChanged` | looks again at the media files of the named folders |
| `media.tree.transcripts` | `User MediaTranscriptWritten`, `User MediaTranslationWritten` | updates the badge of that file |
| `media.tree.transcripts` | `User FiletreeRoots`, `DirChanged` | follows the roots the tree shows |

The `media.tree.transcripts` group exists only while a tree view shows the
badges (option `tree`).

### Events this plugin fires

| Event (`User`) | When | `ev.data` |
| --- | --- | --- |
| `MediaTranscriptWritten` | a transcript sidecar was written | `{ path }` |
| `MediaTranslationWritten` | a translation sidecar was written | `{ path }` |

There is deliberately **no** autocommand that intercepts opening a media file.
Claiming `BufReadCmd *.mp4` globally fights every file tree that has its own
opinion, and turns a `:e` typo into a decode. A consumer that wants it builds it
out of `media.frame` in three lines and owns the decision.
