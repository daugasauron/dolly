# The terminal in Mojo

A second terminal beside the kernel's (`programs/ghostty/display.c`, which stays): a program with a
`/dev/win` window, libghostty-vt for the screen, drawn by [whitney](../whitney) with
[aretha](../aretha) on its CPU+SIMD or GPU path. Under a desktop's manager it is a window; where
there is none, `solo` makes it the page. Its plan is `tasks/20261215-132930-mojo-terminal`.

- [`terminal.mojo`](terminal.mojo), the program: a shell on a pty; the window's keys and text to
  it, its output into the screen; each frame once the manager says the last is shown. The kernel
  terminal's colours; Ctrl+= and Ctrl+- change the font's size; Ctrl+Shift+V, Cmd+V and Shift+Insert
  paste /dev/clip's text, where the page puts a user's paste (Ctrl+V is the program's ^V); typing
  shows the newest output again. The window's title is `terminal: ` and the one its program gives. At its end it prints its frames and how long they took to paint.
- [`ghostty.mojo`](ghostty.mojo): libghostty-vt's terminal and render state, its dirty rows read
  into cells, and its replies to the program (a cursor report) back through the pty.
- [`mouse.mojo`](mouse.mojo): the pointer and wheel. To a program that asked for the mouse, its
  reports; otherwise the primary button selects (Shift even then, Alt for a rectangle), copied to
  /dev/clip when let go, and the wheel scrolls 16 MiB of history by pixels (whitney's `Scroller`), at rest between two
  rows too. A finger's drag is the wheel and runs out after it lifts, and a drag begun by holding still selects.
- [`keys.mojo`](keys.mojo): a window's KEY records through libghostty-vt's key encoder, which
  writes what the program's modes ask for (legacy, the cursor keys' application mode, kitty's
  protocol).
- [`paint.mojo`](paint.mojo): a screen's dirty rows of cells as whitney draws with their damage:
  backgrounds in runs, text from the glyph atlas, underlines, strikethroughs, the cursor.
- [`terminal.c`](terminal.c): what Mojo cannot say on every target: the shell's spawn with C's
  `environ`, the variadic `ioctl` and `fcntl`, and libghostty-vt's `GhosttyString` by value.

## Images

- `mojo-terminal`: the terminal, `terminal`, built in Dolly with libghostty-vt.
- `terminal`: the terminal as the page, under solo.

Tests:
- [`test/terminal-browser.mjs`](test/terminal-browser.mjs): the terminal in a session, under
  solo on the CPU path; the prompt drawn, the page's keys reaching the shell, a row selected and
  copied, then pasted into a command, `exit` ending it.
- [`test/terminal-touch-browser.mjs`](test/terminal-touch-browser.mjs): a finger's drag, hold and tap under cher, a phone upright
  and on its side.
- Natively, with libghostty-vt built from the pinned ghostty (`zig build -Demit-lib-vt`):
  [`test/terminal-state.mojo`](test/terminal-state.mojo) (the screen's cells, colours, cursor,
  dirty rows, a reply through the pty), [`test/terminal-keys.mojo`](test/terminal-keys.mojo) (keys
  in each mode), [`test/terminal-mouse.mojo`](test/terminal-mouse.mojo) (the history, a selection,
  a program's mouse reports and wheel, a bracketed paste) and [`test/terminal-paint.mojo`](test/terminal-paint.mojo) (a screen painted on
  both paths, pixels checked and both paths equal; a 200 by 60 screen whole and one row timed).
