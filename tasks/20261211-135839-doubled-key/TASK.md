# Input: a typed key arrived twice under load (local-llm run 9: /local reached Pi as /llocal)

- STATUS: CLOSED
- PRIORITY: 420
- TAGS: bug,input,regression,0.1.11

## Closed, 15 December 2026

Not reproduced in 3,640 in-browser rounds; the cause is not found. local-llm's editor check names
the layer if a key doubles again (fix/doubled-key-race, 1dff7f9be), and rounds 11g to 11n did not
show it. A recurrence opens a new task with that record.

## State (13 December 2026, 19:12)

Not reproduced, cause not found, after the page's main thread was slowed in the browser (lane B,
13 December, below). Ready to merge: fix/doubled-key-race, test only. local-llm's editor check also
names the key and text records the page sent for what it typed, so a recurrence says whether the
page sent the key twice or a layer below it did. local-llm-browser 10 of 10 alone on :154, both
browsers each run (17:39 to 19:11, round 11m's images, load average 12 to 29 with lane A's loaded
series on CPUs 8-15; work/evidence-2026-12-13/doubled-key-race/local-llm/). The earlier
fix/doubled-key (merged) makes type() send Enter only once Pi's editor shows the text typed, and fail
naming what the editor holds. Open until a recurrence names its layer.

## Slowed in the browser (lane B, 13 December)

Headless, on round 11m's images from a tree off main (work/laneb-dk), typed as local-llm types
(`#keyboard` focused, `keyboard.type` with a 10 ms delay), with Chrome's CPU throttling
(`Emulation.setCPUThrottlingRate`, 20 times) or, in both browsers, a 40 ms busy slice in every 50 ms
of the page's main thread (work/evidence-2026-12-13/doubled-key-race/, the experiments in exp/):

- The page's records (`race.mjs`, the runtime Worker's `postMessage` wrapped): "/local" and Enter,
  300 rounds each way, Chrome throttled, Chrome sliced, Firefox sliced. Every round one press and one
  release per key and no text: the keydown path sends a key and prevents its default in one
  synchronous handler, and a prevented keydown inserts nothing, so `typeChanges` never runs for it.
- The bytes (`race-kitty.mjs`, a janis reader with Pi's kitty flags 7 and a child process alive
  throughout, so janis reads its terminal 10 ms at a time as Pi did while local-llm's engine ran):
  300 rounds each, Chrome quiet, throttled and sliced, Firefox quiet and sliced. All as typed.
- Pi's editor on pi-local (`race-pi.mjs`): 40 rounds each way, the editor checked to hold "/local";
  40 each typing the next "/local" as soon as Escape was pressed; and run 9's own sequence, 100 rounds
  each of five ways with and without a child of Pi's alive (`! sleep 100000`): /local, the model in
  use taken from its list, so /local stops the engine, reloads the model and says "Using ...", and
  the next "/local" typed as soon as it does. All as typed.

Read, not the cause: Ghostty's key encoding (programs/ghostty/display.c), the kernel's terminal read
and the pty (kernel/pty.c), the input module's ring and decode (host/input/kernel.c), the supervisor's
deferred calls and signals (page/process-supervisor.mjs: answers matched by sequence, a retry of an
answered call refused). One fragility found: pi-tui's printable decoding (`decodeKittyPrintable`)
does not look at kitty's event type, so a release or repeat sequence that passed its release filter
(`isKeyRelease`, a match on ":3u") would type its character again; no such sequence was seen. Left as it is, neither reported upstream
nor patched in Pi (coordinator, 13 December): the editor check's records will show if it is ever the
cause.

Not tried: run 9's own conditions, headful Chrome on X11 with the model loaded on a real GPU.

## Hunt (lane B, 11 and 12 December)

Headless, Chrome and Firefox, typed as local-llm types (`#keyboard` focused, `keyboard.type` with a
10 ms delay), on round 11f's images (work/evidence-2026-12-11/doubled-key/, the experiments in
work/evidence-2026-12-11/doubled-key/exp/):
- Pi's editor on pi-local, "/local" then Enter, the editor checked to hold exactly "/local" before
  Enter, the list's title ("Local models ·") after it, Escape and an empty editor: 1,200 rounds
  under round 11g's load (load average 24 to 42, hunt2.txt), 250 quiet. All as typed.
- The bytes: "/local" and Enter typed into a janis reader with Pi's kitty flags (7), every byte
  compared (plain text for presses, CSI codepoint;1:3u for releases): 2,400 rounds under load and
  400 quiet (hunt.txt). All as typed: page, input ring, Ghostty's encoder, pty and janis's readRaw
  delivered each key once.
- Quiet: 160 lines into cat on default, 105 rounds of Pi's editor on pi-minimal.
- Three early "failures" were the experiment's: "Local models" is also in the slash command's
  suggestion ("local … Local models: install, switch…"), so under load Escape went before Pi had
  read Enter; the list opened after it, and the next round's "/local" and Enter chose its first row
  (lfm3: "Install LFM3-1.7B?", or Firefox's "lfm3 · cannot run"). The checks above removed them.

Read, not the cause: the page's keydown sends a key and prevents its default in one synchronous
handler, so the textarea gets no input for that key (unchanged by 2d06737bd, which changed keys
without a code and compositions); the kernel's input ring, the pty's TERMINAL_READ, the supervisor's
deferred retries and janis's readRaw have no path that delivers a byte twice; pi-tui drops kitty's
release sequences before its components. Not tried: run 9's conditions, Chrome headful on X11 with
the model loaded on the GPU.

## Failure

Run 9 of the local-llm series alone on :148 (work/evidence-2026-12-11/local-llm-ten/run-9.log,
22:48 on 11 December 2026, round 11f's images with main's 830c39a14): in Chromium the test typed
`/local` (`page.keyboard.type(value, {delay: 10})` into `#keyboard`, then Enter) and Pi's editor got
`/llocal`, which went to the model as a prompt; the test then waited for /local's list in vain.
The machine was loaded: lane A's GPU stage run on :151 and :149, lane B's X text series on :154 and
:150, and the home planner's test loop. 9 of 10 runs passed.

The page sends a repeat only where the browser marks the event `repeat` (host/input/input.mjs), and
Playwright's type holds no key. Suspect: the keydown path and the textarea's `input` path
(`typeChanges`, since the input-composition fix 2d06737bd on 11 December) both sending one character
when their events are late.

## Next

Lane B (it wrote the input-composition fix): reproduce under load in a headless browser on a
terminal image (no GPU needed), find the race, fix it, and run the input tests ten times alone per
browser, under load as well.
