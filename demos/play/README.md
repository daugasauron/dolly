# play

A video and music player in a window on cher: one C file over FFmpeg's libraries, [whitney](../whitney/README.md)
and `audio@0`.

## Images

- `play`: `play FILE...`, a player worked from the keyboard; its keys are in `man play`.

## How it works

- The sound is the clock: at most a quarter of a second of it is with the browser, and a picture is shown when
  the sound has come to it. A pause takes back what was not heard yet. Without `audio@0`, or where another
  program has it, the wall clock serves.
- A thread reads the file; FFmpeg's decoders run four threads of their own; the window's loop does the rest and
  never waits for the file.
- A seek goes to the key picture before the point asked for, but always onwards when it goes forward.
- A picture larger than the window is made its size by FFmpeg's scaler; a smaller one is enlarged by whitney,
  pixel by pixel.
- FFmpeg here has no SIMD (`--disable-asm`), and no AV1 decoder of its own.

- A broken file ends with what is wrong on standard error and status 1. No more than 256 MB of a file is held
  undecoded, no picture above 8192 x 4608 is decoded, and a file's name and tags are shown as one line of plain
  characters: whitney's `title` is a line of a ctl, where a line break would begin another command.

Test: `npm run test:demos -- play` ([`test/`](test/)): a clip of three colours made in the session plays, seeks,
pauses and ends.
