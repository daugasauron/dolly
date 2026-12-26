# Browser tests sleep a fixed time where they mean "until it is ready": 245 places, 7.5 minutes a pass

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,test,iteration,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed.

## The finding
Counted by a script over `*-browser.mjs`: 245 sleeps of half a second or more in 64 files, 460 s if each runs once. The most:
padu (12 sleeps, 96 s; its launch test 9, 36 s), cyndi (12, 24 s), wine (19), the desktop's clipboard and own tests (13, 14), Godot's flyover (11),
WordCraft (11). The owner's rule since 8 December is no flaky tests; a sleep is a bet on the machine's load, and costs its
full length when the machine is fast.

Read one by one, these stand for a state the test could wait for:
- `demos/cyndi/test/cyndi-browser.mjs:81`: 3 s after the program takes the display, then a click. A slower start loses the click.
  Line 88: 3 s, then the interrupt. If the loop has not begun, another cell is interrupted.
- `demos/deckcraft/test/deckcraft-gpu-browser.mjs:38-39`: Ctrl+S, 5 s, then close. The comment says it: unsaved, the program would ask first.
- `demos/cher/test/phone-shell-browser.mjs:68,85`: 1 s for an animation.
- `test/console-browser.mjs:62`: `sleep 30`, half a second, Ctrl+C, and status 130 is expected. If the command has not started, the
  key reaches the shell's line and the status is another. The line above it shows the way: a program that prints WAITING.

A second kind can never fail, only pass too early, since it checks that something does not happen:
`test/session-unsaved-browser.mjs:33,44,65` (the page does not ask) and `test/perimeter-browser.mjs:61` (no request within 1 s). A
pause is the honest way there. They stay.

The cause is a missing tool. `demos/browser.mjs:29` offers `delay`, and nothing says "the program has drawn and stopped changing". The
page already counts shown frames (`dataset.frameSequence`, `host/display/display.mjs:363`), and cher's own helper uses it
(`demos/cher/test/windows.mjs:21-24`).

No test in `test/` was found that cannot fail at all.

## Ways to reconcile
1. Recommended: one helper in `demos/browser.mjs`, `settled(page)`: frames were shown and the count has not moved for 300 ms (for `gpu@0`,
   `__dolly.gpu.stats.frames`); and for programs with a blinking cursor, the existing `waitForDisplay` on what the test is about to click.
   Then replace the sleeps of cyndi, DeckCraft, padu and `console-browser`, and the others when their file is touched. No image is
   rebuilt. Each changed test runs ten times alone first, as the owner asks.
2. Only the four named tests, without a helper.

## Done when
The named places wait for a state, and the sleeps of half a second or more that remain are pauses before a negative check.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
