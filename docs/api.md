# Lua API

The point of this plugin is to be consumed. The whole surface:

```lua
local ok, media = pcall(require, "media")
if not ok or not media.available() then
  return -- degrade; do not error
end

media.setup({})                         -- optional
media.is_video(path)                    -- by extension, no process started; also is_audio, is_media
media.probed(path)                      -- what is already known, synchronous, may be nil

media.probe(path, function(probe, err)
  -- probe.duration, .width, .height, .fps, .video_codec, .has_audio, …
end)

media.frame(path, { at = "10%", width = 800 }, function(png, err)
  -- png is a path to a PNG on disk; hand it to whatever draws pictures
end)

media.prefetch_frame(path, { at = "20%", width = 800 })  -- render it now, ask for it later

media.sheet(path, { rows = 3, cols = 4 }, function(png, err) end)
media.waveform(path, {}, function(png, err) end)                     -- sound equivalent of a poster frame
media.spectrogram(path, {}, function(png, err) end)                  -- same shape, frequency content instead
media.play(path)                                                     -- hand off to the configured / system player

media.frames(path, { count = 24, fps = 12 }, function(pngs, err) end)  -- a run, for block-graphics playback
media.audio(path, { at = 0 }, function(handle, err) end)              -- sound for that run — see media.audio_available()

media.transcribe(path, {}, function(transcript, err)                  -- speech to text; see media.transcribe_available()
  -- transcript.text, transcript.segments = { { s, e, text }, … }
end)

local handle = media.play_window(path, { at = 90 })                  -- a real mpv window; see media.player_available()
-- handle.stop()  -- ends the window and its process tree; idempotent, and run for you at :qa

media.transcribe_available()            -- is any engine installed and usable
media.audio_available()                 -- is mpv there (player_available() asks the same)
media.clear_cache()                     -- deletes the cached files, returns how many
```

Every callback runs exactly once and on the main loop, so it may touch the
Neovim API. A cache hit still calls back asynchronously — a function that is
sometimes synchronous is the harder contract to write against.

`require("media.ui").summary(probe)` returns the one-line form
(`1920x1080 · 4:32 · h264 · 100 MB`) so two consumers do not invent two
different words for the same file.

`media.transcribe` hands back the `Media.Transcript` and nothing else — it
does not write a buffer, a sidecar or a subtitle file itself, the same
division `media.frame` draws with `media.ui.show_image`. `:Media transcribe`
(and its `out=` argument) is the thing that calls
`require("media.output").deliver(path, transcript, mode)`; a consumer wanting
the same delivery calls it directly.

```lua
local output = require("media.output")

output.MODES                            -- { "buffer", "sidecar", "srt", "vtt" }
output.is_mode("srt")                   -- true; check this BEFORE a run, not after
output.written_path(path, "srt")        -- "<path>.srt", or nil for a buffer
output.written_path(path, "srt", "translate") -- "<path>.EN.srt", the file of a translation
output.deliver(path, transcript, "srt") -- ok, err
output.deliver(path, transcript, "srt", { force = true }) -- write over an existing file

-- asked before the run: note the file at the yes, and there is no second question while it is as it was
local approved = require("media.output.overwrite").approve(output.written_path(path, "srt"))
output.deliver(path, transcript, "srt", { approved = approved })
```

`transcript.task` is what the run was asked for. `"translate"` sends `deliver`
to the file of the translation (`<path>.transcript.EN.md`, `<path>.EN.srt`,
`<path>.EN.vtt`), never to the one of the transcript.

A file that is there already is not written over without a question. `deliver`
then returns `nil`, and `opts.on_done(ok, err, kept)` gets the outcome; it is
called only in that case. Without a UI `deliver` returns `false` and the reason.
A text that was refused either way is in the buffer `kept` (the third value).

### Giving up on a still

`media.frame`, `media.waveform` and `media.spectrogram` return a handle:

```lua
local handle = media.frame(path, {}, function(png, err) show(png) end)
handle.cancel()  -- the cursor moved on
```

After `cancel()` the callback is not called. A render that still waits for a
slot, and that nobody else asked for, leaves the queue; one that already runs
is finished, and its PNG is in the cache for the next one who asks. A file
without a video stream or cover art answers `frame` with the error
`require("media.core.frame").NO_PICTURE`.

### Rendering a still before it is asked for

`media.prefetch_frame` is `media.frame` with nobody listening: it starts the
render, returns immediately, and reports nothing. It exists for a consumer
stepping through a file, which knows where the reader is going next — the
hover in `hover.nvim` asks for page *n+1* the moment page *n* is on screen, so
the decode happens while the reader looks at the picture rather than after
they press the key.

```lua
media.frame(path, { at = here, width = w }, function(png, err)
  if png then
    show(png)
    media.prefetch_frame(path, { at = next_offset, width = w })  -- same width!
  end
end)
```

Two things make this cost nothing when it is not needed. `media.core.cache`
joins a render already in flight and answers a finished one from a single
`fs_stat`, so the real request behind a prefetch never starts a second ffmpeg;
and errors are swallowed, because a still nobody asked for failing is not an
event the reader should hear about.

**The step cursor stays with the consumer, deliberately.** media.nvim renders
and caches but does not track where anyone is in a file — two consumers
scrubbing the same one must not share a cursor. So the offset arithmetic is
the caller's, and this call is only the request to have the answer ready.

**Pass the same `width` the real call will use.** A different width is a
different cache entry: the prefetch would render a second PNG and the real
request would still wait for its own.

### Reporting which step a run is on

`media.transcribe`'s `opts.on_phase` is called as each of the two long steps
begins — extracting the WAV, then the engine's own run:

```lua
media.transcribe(path, {
  on_phase = function(info)
    -- info.phase  : "normalize" | "transcribe"
    -- info.engine : the resolved engine's id, once the run has one
  end,
}, function(transcript, err) end)
```

It carries **data, not an indicator**. What draws it is the caller's decision,
which is how `hover.nvim` asks for a transcript in the background without a
float appearing over it; `:Media transcribe` is what turns the same callback
into a `lib.nvim.progress` handle. A caller that joins a run already under way
is told the current step immediately, rather than watching an indicator that
says nothing until the next step happens to begin.

The handle `media.transcribe` returns cancels the **whole** pipeline — WAV
extraction as well as the engine — and one caller giving up never takes the
result away from another still waiting on the same run.

### Serialising without delivering

Both subtitle formats are pure functions on a transcript, so anything that
wants the document rather than the file takes it straight:

```lua
local srt = require("media.output.srt").serialize(transcript)  -- SubRip
local vtt = require("media.output.vtt").serialize(transcript)  -- WebVTT
```

Nothing there touches disk, ffmpeg or an engine. The shared preparation —
dropping empty segments, repairing a zero-length one without discarding its
text, and collapsing a blank line that would otherwise end the cue — is
`require("media.core.segments").cues(segments)`, and both serialisers read it
so the two formats cannot disagree about what a transcript says.

### In a tree view

`require("media.integrations.tree")` is what the [`tree`](configuration.md#tree)
option switches: `register(opts)` puts a decorator `transcript`, a previewer
`media` and the actions `media.transcribe`, `media.play` and `media.sheet` at
`lib.nvim.tree.registry`, `unregister()` takes them out. Its parts are usable
on their own:

```lua
local tree = require("media.integrations.tree")

tree.previews(node)        -- is this a node media.nvim has a picture for (by extension)
local cancel = tree.preview(node, ctx, function(result)
  -- result.image: a PNG on disk (a still, or the waveform of an audio file)
  -- result.lines: with ctx.trigger == "cursor": the record of the file, nothing is rendered
  -- result.title: one line about the file, when it is known
  -- result.note:  one line instead of a picture ("ffmpeg not found ...")
end)

tree.transcribe(paths)     -- one path or a list: each into its sidecar, one after another;
                           -- false when nothing was started (no engine, no media file, or no UI
                           -- to ask in about a transcript that is there: { force = true } as the
                           -- second argument writes without a question)
tree.play(path)            -- what `:Media play <path>` does
tree.sheet(path)           -- what `:Media sheet <path>` does; false without ffmpeg

tree.rescan()              -- look for transcripts again below every root, in the background
tree.sync()                -- only below a root that is new; forget one no tree shows any more
tree.refresh(path)         -- look at one media file again
tree.refresh_dirs(dirs)    -- look at the media files of these folders again (what `User FiletreeFsChanged` does)
tree.roots()               -- the folders that are scanned: the roots the trees show
tree.last_scan(root)       -- what the scan of that root found (without `root`: the last one that ended)
```

The roots come from the tree: a decorator's `subscribe(emit, ctx)` is handed
`ctx.roots()` by filetree.nvim, and `User FiletreeRoots` says when they change.
A tree that hands no `ctx` stands for the working directory.

`preview` returns at once and starts no player; `cancel()` drops the answer.

Which media files below a folder have a transcript is
`require("media.hub.transcripts")`: `scan(root, on_done)` in the background
(the returned function cancels it), `scan_sync(root)` in one go, and
`status(path)` for one file (`"ok"`, `"stale"`, `"translated"` when only a
translation is there, or `nil`). A scan answers
`{ root, transcripts = { [path] = "ok" | "stale" | "translated" }, partial, entries }`.

After media.nvim wrote a sidecar it fires `User MediaTranscriptWritten` with
`data = { path = <the media file> }`. A translation is not
the transcript of the file and fires `User MediaTranslationWritten` instead,
with the same `data`.
