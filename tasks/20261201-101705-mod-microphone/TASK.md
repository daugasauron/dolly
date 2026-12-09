# Module review: microphone@0, the default microphone, behind the browser's permission prompt

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: modules,host-modules

The owner (2026-12-01), on the audit's question about trusted code: "I want you to investigate and improve each module separately. Some modules should be more stable than others, if there's some weird one it doesn't matter much, GPU is mostly for show at this point, but runtime and display are very important."

Stability wanted: medium.

## What it owns ([`host/microphone/module.json`](../../host/microphone/module.json))

Imports: `env.dolly_microphone_dispatch`.

- `host` (80 lines): [`host/microphone/microphone.mjs`](../../host/microphone/microphone.mjs)
- `files` (155 lines): [`host/microphone/provider.mjs`](../../host/microphone/provider.mjs), [`host/microphone/worklet.mjs`](../../host/microphone/worklet.mjs)
- `kernel` (18 lines): [`host/microphone/kernel.c`](../../host/microphone/kernel.c)
- `client` (75 lines): [`host/microphone/client.c`](../../host/microphone/client.c)
- `contracts` (44 lines): [`host/microphone/dolly-microphone-0.wat`](../../host/microphone/dolly-microphone-0.wat)
- `headers` (48 lines): [`host/microphone/microphone.h`](../../host/microphone/microphone.h), [`host/microphone/microphone-abi.h`](../../host/microphone/microphone-abi.h)


## The review

What the module gives and to whom; whether each file it names is its own; its open tasks
(`tatr ref`, `grep -rl microphone@ tasks/`); its tests and what they leave out; defects found.
Fixes that stay inside the module are made and tested in both browsers; a change to its contract
or to another module is written here for the owner, not made.

## Done when

A dated State here says what was reviewed, what was fixed (commits, tests) and what is left.

## State, 1 December 2026 (night review)

Read the provider: capture only through `getUserMedia` (the browser's prompt), audio only, one capture at a time (`EBUSY`), `ENODEV` without the browser's APIs, a read checked against `DOLLY_MICROPHONE_MAX_FRAMES`. No defect found. Merged into `docs/audio.md`.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. No review was made since the owner's request of 1 December. When reviews resume, runtime@0 and display@0 come first (the owner: "runtime and display are very important").
