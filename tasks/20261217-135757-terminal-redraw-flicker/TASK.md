# The Mojo terminal shows a shell's line half redrawn (the cursor at the line's start); cher's keys reloaded from a live session

- STATUS: CLOSED
- PRIORITY: 690
- TAGS: mojo-terminal,cher,owner

## The owner (17 December 2026, 13:50, trying cher on 9157 at laneb-win df30e2a9c)

"I'm noticing one small thing on the terminal. If I spam letters and backspace at the same time,
sometimes the line flickers and the cursor is visible at the leftmost position on the screen, even
though it's actually in the middle somewhere. This is only a flicker. It's on firefox and chrome.
The speed is great. Where is the config file to change keybindings and how can I "reload" it from a
live session?"

## The owner (14:00, after the answer)

"I want ~/.config/cher/keys to be the ONLY file for this. Not a separate default file." Done
(laneb-win 609ee2fec, c5d5dfade): cher reads `$HOME/.config/cher/keys` and nothing else (none there:
it runs with no keys bound and says so); cher-build installs demos/cher/keys as
`/home/dolly/.config/cher/keys` (the kernel's HOME, kernel/dolly.c); `/etc/cher/keys` is gone; the
keys' comment and cher's man page say so.

## The owner (about 17:15): "the leader key doesn't register? I can't change workspace?"

My keys change (609ee2fec) dropped `FILE /etc/cher/keys` and declared nothing for its new place, so
the image's snapshot pruned /home/dolly/.config/cher/keys and cher ran with no keys bound. Fixed:
`FILE /home/dolly/.config/cher/keys` in cher-build (dc3c5589f). The workspaces test writes its own
keys file, so it could not see this: a check that the image keeps its keys is due.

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
  solve it). Its kin is queued for the next core round: fix/slop-atomic-prompt (work/flicker-core,
  16 December: the newline and the next prompt in one write, the Enter flicker); redraw_line's four
  writes as one could join that branch if a terminal without the settle shows it.

## Verify

- cher rebuilt and served on 9157; the owner's own repeat (letters and backspace spammed, Firefox and
  Chrome): no frame with the cursor at the start of the line.
- `demos/mojo-terminal/test/terminal-browser.mjs` passes in both browsers.
- Reload: `mkdir -p ~/.config/cher && cp /etc/cher/keys ~/.config/cher/keys`, edit, then `` ` r ``:
  the panel shows the change.

## In main (18 December 2026, 06:25)

In main with cher's merge (33199c69f). `demos/mojo-terminal/test/terminal-browser.mjs` on the merged
images: passed in Chrome and Firefox (night-1201 build/cher-tests-mojo-terminal.log). Served on 9157
(/cher/, /cher-cpu/). Left: the owner's own repeat of letters and backspace there.

## Closed (18 December 2026, 18:59)

Done: the terminal shows output once it settles (2 ms, 8 ms at most) and a cursor that only moves (e918bf375), in main and served on 9157. Reopen if the owner still sees the half-drawn line.
