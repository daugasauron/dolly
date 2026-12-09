# Module review: audio@0, stereo PCM playback

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/audio/module.json`](../../host/audio/module.json))

Imports: `env.dolly_audio_dispatch`.

- `host` (47 lines): [`host/audio/audio.mjs`](../../host/audio/audio.mjs)
- `files` (117 lines): [`host/audio/provider.mjs`](../../host/audio/provider.mjs)
- `kernel` (18 lines): [`host/audio/kernel.c`](../../host/audio/kernel.c)
- `client` (68 lines): [`host/audio/client.c`](../../host/audio/client.c)
- `contracts` (35 lines): [`host/audio/dolly-audio-0.wat`](../../host/audio/dolly-audio-0.wat)
- `headers` (42 lines): [`host/audio/audio.h`](../../host/audio/audio.h), [`host/audio/audio-abi.h`](../../host/audio/audio-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl audio@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Skimmed the page side: a write is checked against the contract's minimum and maximum frames, and refused with `EAGAIN` past one second queued or the buffer count. `docs/audio.md` rewritten with microphone in it.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
