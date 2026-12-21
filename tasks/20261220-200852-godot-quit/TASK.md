# Godot's editor sometimes takes no Ctrl+Q after running a game, and draws nothing (godot-gpu flaky)

- STATUS: CLOSED
- PRIORITY: 990
- TAGS: bug,tests,gpu,godot,0.1.11

The owner, 21 December 2026 05:08: there should be NO flaky tests.

## State (2026-12-21 05:09)

Round 21's gpu stage (0.1.11's release round, the iPhone batch) failed demos/godot/test/godot-gpu-browser.mjs
in Firefox (Chromium passed): after the editor ran the 2D game, Ctrl+Q for a minute was not taken,
"the editor drew 0 frames in 5 s", and the page was blank (build/godot-editor-quit-firefox.png in
night-1201). The same symptom in Chromium in round 16e (tasks/20261207-222608-no-flaky-tests, line
~198: Ctrl+Q for 20 minutes); then the test bounded the quit to a minute and reported frames and a
screenshot (8e3879626), passed 10 of 10 alone, and the cause was never found. So: an intermittent
hang of the editor after its game, not understood, possibly made likelier by the batch (its
processes' memory) or not.

Plan: after round 21's gpu stage, reproduce alone in Firefox (and Chromium) with the page's and
Workers' console captured and the session's processes read when it hangs; find the cause; fix it;
then 10 of 10 alone in both browsers before the round again.

06:16: reproduced: Chromium's run, then Firefox's (demos/browsers.mjs's order, the gpu stage's):
Firefox hangs within 1 to 5 editor rounds (5 of 5 such sequences); Firefox alone passed 21 of 21,
Chromium 30 of 30. At the hang (pid of godot-editor running, 1.1 GB; its game ended normally,
LABEL in run.out): gpu@0 is idle and healthy: no packet in 5 s, no WebGPU promise pending, no
frame waiting to show, the runtime Worker's frame counter advancing (~59/s), the page visible and
focused, its animation frames running. So the editor stops sending: it is stuck in its own process
after its game ends, not in the GPU path. Instrumented locally in night-1201 (host/gpu/worker.mjs
DEBUG lines; demos/godot/test/zz-godot-quit-debug.mjs, the editor step looped with /proc via
console@0); both go before the round. Next: CPU at the hang (spinning or blocked), then the call
the editor is in.

07:30: cause found and fixed (fix/godot-quit, 68c0526ff, test only). The editor's main loop kept
running (Firefox profiler: 3,056 stack changes in 45 s), its reader took every Ctrl+Q (input
records logged at the process boundary), and Enter at the hang quit it: a modal dialog was up.
The test pressed Ctrl+Q as soon as the editor's window was back; the game was then still ending
(Godot tears its renderer down before its display server): it held the page's keys (the first
Control press went to it), and the editor, which hears from its debugger that its game ended
(a deferred stop_child_process), still counted it as running, so Ctrl+Q opened "Stop running
project before exiting the editor?" (editor_node.cpp, SCENE_QUIT), which takes every later
Ctrl+Q. Each browser hit it mostly right after the other browser's run (cold timing). Fix: the
quit loop alternates Ctrl+Q and Enter (Stop & Quit). Editor step looped: 3 sequences of 8+8,
all passed, Enter needed in about half the rounds. Next: 10 full runs alone (both browsers each).

## Closed (21 December 2026, 08:36)

Fixed by 68c0526ff (merged into round/21, be660c376). godot-gpu-browser.mjs passed 10 of 10 alone
(unit round21d on b20bd48eb, 07:42 to 08:33), each run Chromium then Firefox, the order that
exposed it; before that the editor step looped 48 of 48 (3 sequences of 8 per browser).
