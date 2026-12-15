# The terminal in Mojo

A second terminal beside the kernel's (`programs/ghostty/display.c`, which stays): a program with a
`/dev/win` window, libghostty-vt for the screen, drawn by [whitney](../whitney) with
[aretha](../aretha) on its CPU+SIMD or GPU path. Under a desktop's manager it is a window; where
there is none, `solo` makes it the page. Its plan is `tasks/20261215-132930-mojo-terminal`.

- [`terminal.mojo`](terminal.mojo), the program: a shell on a pty; the window's keys and text to
  it, its output into the screen; each frame once the manager says the last is shown.
- [`ghostty.mojo`](ghostty.mojo): libghostty-vt's terminal and render state, its dirty rows read
  into cells, and its replies to the program (a cursor report) back through the pty.
- [`keys.mojo`](keys.mojo): a window's KEY records through libghostty-vt's key encoder, which
  writes what the program's modes ask for (legacy, the cursor keys' application mode, kitty's
  protocol).
- [`paint.mojo`](paint.mojo): a screen's dirty rows of cells as whitney draws with their damage:
  backgrounds in runs, text from the glyph atlas, underlines, strikethroughs, the cursor.
- [`terminal.c`](terminal.c): what Mojo cannot say on every target: the shell's spawn with C's
  `environ`, the variadic `ioctl` and `fcntl`, and libghostty-vt's `GhosttyString` by value.

Tests:
- [`test/terminal-browser.mjs`](test/terminal-browser.mjs): the terminal built in a session, under
  solo on the CPU path; the prompt drawn, the page's keys reaching the shell, `exit` ending it.
- Natively, with libghostty-vt built from the pinned ghostty (`zig build -Demit-lib-vt`):
  [`test/terminal-state.mojo`](test/terminal-state.mojo) (the screen's cells, colours, cursor,
  dirty rows, a reply through the pty), [`test/terminal-keys.mojo`](test/terminal-keys.mojo) (keys
  in each mode) and [`test/terminal-paint.mojo`](test/terminal-paint.mojo) (a screen painted on
  both paths, pixels checked and both paths equal; a 200 by 60 screen whole and one row timed).
