# Godot's editor sometimes takes no Ctrl+Q after running a game, and draws nothing (godot-gpu flaky)

- STATUS: OPEN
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
