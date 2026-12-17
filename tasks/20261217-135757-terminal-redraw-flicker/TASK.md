# The Mojo terminal shows a shell's line half redrawn (the cursor at the line's start); cher's keys reloaded from a live session

- STATUS: OPEN
- PRIORITY: 690
- TAGS: mojo-terminal,cher,owner

## The owner (17 December 2026, 13:50, trying cher on 9157 at laneb-win df30e2a9c)

"I'm noticing one small thing on the terminal. If I spam letters and backspace at the same time,
sometimes the line flickers and the cursor is visible at the leftmost position on the screen, even
though it's actually in the middle somewhere. This is only a flicker. It's on firefox and chrome.
The speed is great. Where is the config file to change keybindings and how can I "reload" it from a
live session?"

## Found

- Slop's line editor redraws a line in four writes, each flushed (`programs/slop.c` `redraw_line`):
  `\r\033[2K`, the prompt, the line, the cursor moved back (`\033[ND`). The Mojo terminal
  (`demos/mojo-terminal/terminal.mojo`) presented after every read of the pty whenever the last
  frame was shown, so a frame could fall after the first write: the line empty, the cursor at its
  start. Native terminals wait a moment for more output before drawing (kitty's input_delay).
- cher reads `~/.config/cher/keys`, else `/etc/cher/keys` (`demos/cher/bindings.mojo`), and has a
  `reload` action, but the default keys bound nothing to it: a live session could not reload.

## Done (feature/cher-day, laneb-win 883f5d53a, 9924d98f2)

- The terminal shows output once none has come for 2 ms, or 8 ms after it began coming (a flood
  still shows each frame); the poll waits for that, not longer. Echo gains at most 2 to 3 ms.
- `leader+r reload # this file again` in the default keys (demos/cher/keys).
- Not changed: Slop writing its redraw at once (a seed change; the terminal is where native ones
  solve it).

## Verify

- cher rebuilt and served on 9157; the owner's own repeat (letters and backspace spammed, Firefox and
  Chrome): no frame with the cursor at the start of the line.
- `demos/mojo-terminal/test/terminal-browser.mjs` passes in both browsers.
- Reload: `mkdir -p ~/.config/cher && cp /etc/cher/keys ~/.config/cher/keys`, edit, then `` ` r ``:
  the panel shows the change.
