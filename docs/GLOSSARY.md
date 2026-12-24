# Glossary

The words this repository uses, explained as far as they matter here. It is not
a manual: each entry says what the term means in media.nvim and where to read
more. How to use the commands is in [commands.md](commands.md).

- [Terms of this plugin](#terms-of-this-plugin)
- [Speech to text](#speech-to-text)
- [Formats and standards](#formats-and-standards)
- [Neovim](#neovim)
- [Tools and libraries](#tools-and-libraries)

## Terms of this plugin

| Term | Meaning here | More |
| --- | --- | --- |
| **Probe** | Describing a file: length, size, bitrate, codecs, resolution. The bare `:Media` does it for the file under the cursor. | [commands.md](commands.md#media-probe-path) |
| **Poster frame** | One still of a video as a PNG, taken at `10%` of the length by default. | [commands.md](commands.md#media-frame-path-at-width) |
| **Contact sheet** | A grid of stills spread over the whole running time, in one picture. | [commands.md](commands.md#media-sheet-path-rows-cols-width) |
| **Frame run** | A numbered sequence of stills of a stretch of a file, for a consumer that turns them into moving picture (`media.frames()`). | [scope.md](scope.md) |
| **Waveform, spectrogram** | Pictures of the audio track: how loud it is over time, and which frequencies are in it. | [commands.md](commands.md#media-waveform-path-width-height) |
| **Cover art** | The picture in a tagged audio file. It does not make the file a video: `has_video` and `has_cover` are separate. | [scope.md](scope.md) |
| **Sidecar** | A file next to the source that holds its text: `.ocr.md`, `.text.md` or `.transcript.md`. It is plaintext, so it is as sensitive as the source. | [commands.md](commands.md#media-text-path-out) |
| **Stale** | A sidecar older than its source, marked `!` in the dashboard. | [commands.md](commands.md#media-dashboard-cfilecwd-pathdir) |
| **Dashboard** | One list of the images, PDFs, audio files and videos below a scope (`cwd`, `cfile`, `path=`), saying whether each one's text is there. | [commands.md](commands.md#media-dashboard-cfilecwd-pathdir) |
| **`play` / `window`** | `play` hands the file to your player or the system's default; `window` opens it in an mpv window that is closed when Neovim quits. | [commands.md](commands.md#media-window-path-at-screen) |

## Speech to text

| Term | Meaning here | More |
| --- | --- | --- |
| **Engine** | The local program that transcribes: whisper.cpp, faster-whisper or openai-whisper. `auto` takes the first one that is installed and has a usable model. | [commands.md](commands.md#the-engines) |
| **Model** | What the engine recognizes speech with: a size name such as `small`, or a file. It is downloaded only where `allow_download` permits it. | [commands.md](commands.md#the-engines) |
| **`task=translate`** | The engine's own translation, into English only. It is written to a file of its own, such as `.transcript.EN.md`. | [commands.md](commands.md#a-translation-is-a-file-of-its-own) |

## Formats and standards

| Term | Meaning here | More |
| --- | --- | --- |
| **SRT / VTT** | The two subtitle formats a transcript can be written as. | [commands.md](commands.md#where-the-transcript-goes) |
| **OCR** | Reading text from a picture. It can misread, so its sidecar is named `.ocr.md`; images.nvim does it. | [commands.md](commands.md#media-text-path-out) |

## Neovim

| Term | Meaning here | More |
| --- | --- | --- |
| **`<cfile>`** | The file name under the cursor; a command without a path tries it before the current buffer's file. | [`:help <cfile>`](https://neovim.io/doc/user/cmdline/#%3Ccfile%3E) |
| **Health check** | `:checkhealth media`: tools, cache, optional plugins and engines. | [health.md](health.md) |

## Tools and libraries

| Term | Meaning here | More |
| --- | --- | --- |
| **ffmpeg / ffprobe** | `ffprobe` reads the facts of a file, `ffmpeg` renders the pictures and extracts the audio. | [ffmpeg](https://ffmpeg.org/documentation.html) |
| **mpv** | Player behind `window` and behind the sound of moving previews; optional. | [mpv](https://mpv.io/) |
| **lib.nvim** | Shared base of the plugins of this family: command layer, notifications, file writes, progress. | [lib.nvim](https://github.com/WKDSteve/lib.nvim) |
| **testing.nvim** | Test runner of this family; runs the specs headless. | [testing.nvim](https://github.com/WKDSteve/testing.nvim) |
