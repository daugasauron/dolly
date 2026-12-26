# A wheel event does nothing until the pointer has moved once

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: bug,input,0.1.11

Seen by the home planner's test on 14 December: in a Dolly page, a wheel event over a program's
window has no effect unless a pointer move came first; the test now moves the pointer a pixel, as
a hand would. A person who scrolls right after the page opens, or after the pointer entered without
a move event, loses the scroll. Find where input@0 (host/input) or the program's toolkit needs a
position before it routes a wheel, and route the wheel at its own coordinates.

Done when: a wheel as the first pointer event scrolls, tested in both browsers.

## Done (lane A, 14 December 2026; fix/wheel-position)

Evidence: `work/evidence-2026-12-15/wheel/`.

- Cause: input@0's scroll record carries no position, and the page sent the wheel alone
  (host/input/input.mjs), so a program routed it where the last move had left the pointer: nowhere
  before any move, or another window after the pointer came in without one. The page now sends the
  wheel's position (a move record) before its scroll, as a finger's scroll already did; a locked
  pointer keeps only its relative motion. Page side: rebuilds nothing, and the contract is unchanged.
- Test: terminal-browser's program asks for button reports alone (no motion) and reads the first
  report, a wheel dispatched at another cell with no move before it. With main's input.mjs it read
  the wheel at 157;26, the last position, not the wheel's 10;3 (`before-fix-chromium.log`).
- terminal-browser 10 of 10 alone per browser, headless, on round 11n's images (`runs.log`).

## Closed (17 December 2026)

fix/wheel-position is in main (the page sends the wheel's position before its scroll; terminal-browser 10 of 10 per browser).

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
