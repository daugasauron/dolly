# The craft apps' close chord on the page takes AltGr+W on Windows layouts that type with it

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: input,craft,0.1.10

Found by the Fable review of round 5 (4 December 2026), read from the code, not run.

On the page, which has no window manager, WordCraft, GridCraft, PhotoCraft and zenity close their
window on Ctrl+Alt+W, as IceWM's chord does on the desktop (`demos/craft/platform/winit/event_loop.rs`,
`closes_window`: the physical key `KeyW` with exactly Ctrl and Alt held). `host/input/input.mjs`
builds the record's modifiers from `ctrlKey` and `altKey`, and browsers on Windows report AltGr as
both. On layouts where AltGr+W types a character (`|` on Czech, Hungarian, Croatian and Slovenian
keyboards) that keystroke closes the app instead of typing.

The record names the key as a KeyboardEvent does, so the chord could also require the key to be
`w`, but that drops the chord on layouts whose W key is another letter (Ctrl+Alt+W on a Russian
layout reports `ц`). The exact answer is AltGraph as a modifier of its own in input@0's records
(`getModifierState("AltGraph")`), which changes the contract.

Decided (the owner, 5 December 2026: "Do what makes sense"): input@0's records gain
`DOLLY_INPUT_MOD_ALTGRAPH`, set from `getModifierState("AltGraph")` (`modifiers()` in
`host/input/input.mjs`), and a key whose event holds AltGraph reports neither Ctrl nor Alt for it, as
the browser's own text input treats it. `closes_window` then sees AltGr+W as AltGraph and types; a
program reading only Ctrl and Alt is unchanged.

Done when AltGr+W types its character in the craft apps on the page and Ctrl+Alt+W still closes
them, with a case in the craft apps' input test.

## State, 5 December 2026

Implemented on `fix/round7-a` for round 7: `DOLLY_INPUT_MOD_ALTGRAPH` = 64 in
`host/input/dolly-input-0.wat`. `modifiers()` in `host/input/input.mjs` sets it whenever the event's
`getModifierState("AltGraph")` holds, and leaves out Ctrl and Alt only when AltGraph comes with both,
as browsers on Windows report AltGr; otherwise Ctrl and Alt are as the event has them, so Option on
macOS keeps Alt should Firefox report it as AltGraph too (as remembered of Gecko, not checked).
`DOLLY_INPUT_ABI_DIGEST` moves (8ae995a8 to 36f73a3f), so every program that links libdolly-input
rebuilds; `input-abi.h` is in the seed's C runtime source (`libc/prepare.sh` copies every module
header), so the image build ID moves too.

Measured in headless Chrome and Firefox (a page serving only `input.mjs` and `abi.mjs`): a keydown
with `modifierAltGraph`, `ctrlKey` and `altKey` gives a record with modifiers 64, as does
`modifierAltGraph` alone; `modifierAltGraph` with `altKey` gives 68 (Alt and AltGraph); Ctrl+Alt
gives 6. A pointer record follows the same rule: `pointerEvent()` copies AltGraph for the Worker,
which writes it (the same four cases give the same modifiers, measured in both browsers through
`InputTransport`). `test/input-keys-browser.mjs` asserts both on the page; it cannot run on this tree's
`dist`, whose images are for the seed before the change ("system inputs are stale").
`demos/wordcraft/test/wordcraft-gpu-browser.mjs` types AltGr+W after the pasted paragraph, checks the
window stays open and reads `Pasted from the browser.|` from the saved file.

Left: both tests on round 7's images (WordCraft's needs the GPU display). If Firefox on macOS
reports Option as AltGraph, Ctrl+Option+W there reads as Windows' AltGr does, AltGraph alone, and
does not close a craft app.

Not covered, from the Fable review of `fix/round7-a`: on the X desktop the page's records reach the
X server, and `demos/x11/x11-window/x11-window.c` builds a window's modifiers from X state, where the
ControlLeft keydown that Windows sends before AltGr's still holds Control. AltGr+W there probably
still closes a window on Windows, as IceWM's Ctrl+Alt+W does. Not a round blocker; it needs its own
look (how the X server maps AltGraph, and whether the earlier ControlLeft should reach it).

## Closed, 9 December 2026

Round 10o (`b08125a3f`) passed `test/input-keys-browser.mjs` and `wordcraft-gpu-browser.mjs`, which
types AltGr+W after the pasted paragraph and checks the window stays open, in both browsers. The X
desktop's case moved to `20261209-011720-x11-altgr`.
