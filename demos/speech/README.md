# Speech

Speech to text from the browser's microphone, recognised inside Dolly:
[transcribe.cpp](https://github.com/handy-computer/transcribe.cpp) and its ggml
compiled by Dolly's `cc`, reading NVIDIA's Parakeet TDT-CTC 110M model. One
image writes what it hears; another puts speech and Pi's menu a finger taps in
the place of a keyboard, for Pi on a phone.

## Images

- `transcribe`: the transcribe.cpp library and its ggml, for speech programs.
- `speech-to-text-mic`: Speak, and what the microphone hears is written as text. English.
- `speech-to-text`: `speech-to-text` with Parakeet and Silero VAD, on `microphone@0`.
- `voice`: `voice` with the Parakeet model, on `microphone@0`, `touch@0`, `pty@0`.
- `parakeet`: NVIDIA's Parakeet TDT-CTC 110M speech model (English, 135 MB).

Open `/speech-to-text-mic/` and allow the microphone; build with
`npm run image -- speech-to-text-mic`.

The image is a base and a package. A recipe that declares the host
modules installs the same: `INSTALL` of `speech-to-text` or `voice`. `default`
declares neither `microphone@0` nor `pty@0`: there `amy install speech-to-text`
has `nena` enable the microphone (and `voice` also `pty@0`); the browser asks
before it gives the microphone to the page. `parakeet` installs anywhere.

## speech-to-text

The image starts `speech-to-text`. Words appear while they are spoken: the
line is shown dim and the model revises it until 1.5 s without speech end it.
After 15 s a breath (0.3 s) ends the line, and at 30 s it ends anyway. Ctrl+C
leaves a shell, where `speech-to-text [MODEL.gguf [DETECTOR.gguf]]` listens
again.

## voice

`voice MENU [MODEL.gguf] -- PROGRAM` runs PROGRAM on a pseudo-terminal (`pty@0`) in all but the
terminal's last rows, where it shows what it hears, and gives the page the buttons MENU describes,
which the page shows before its Paste in a bar below the terminal (`touch@0`,
[input](../../docs/input.md#touch)). A button types its text, or types what was said; the keyboard
and a paste still reach PROGRAM. The microphone is open only while voice listens.

Nothing that is said leaves the page: the sound goes from `microphone@0`
([audio](../../docs/audio.md#microphone)) to the model in Wasm memory.

## Key files

- [`hearing.h`](hearing.h): the microphone's 48 kHz brought down to the
  model's 16 kHz, and the line being spoken, which a second thread gives to
  the model again, whole, whenever the model is free.
- [`speech-to-text.c`](speech-to-text.c): Silero VAD tells speech from other
  sound, 32 ms at a time; a stretch of speech is a line.
- [`voice.c`](voice.c): the program on its pseudo-terminal, its buttons and
  their presses, typing, and the program's pipe.
- [`Dollyfile-transcribe`](Dollyfile-transcribe): the engine's CPU backend
  with threads and Wasm SIMD.

## Limits

- English only; no timestamps.
- The model is not a streaming one: the longer a line, the longer each
  hearing of it takes, so the text falls further behind towards the end of a
  long line. Four threads on the CPU, no GPU.
- A phone hears slowly. On a Mode1 MD06P (Helio G80 class, 4 GB) the text
  was 3 to 7 s behind an 11 s sentence, further behind the longer it went;
  this desktop is 16 times faster. The image loaded and ran there in Chrome
  152 with 1.9 GB free.
- Pi's lists still want the arrow buttons: the menu cannot tell when one is open.
- While voice has the fingers, a drag over Pi's rows scrolls nothing.
- Why this engine and model, and what was measured:
  [task](../../tasks/20261010-181500-speech-to-text/TASK.md).

Test: `npm run test:demos -- speech` ([`test/`](test/)).
