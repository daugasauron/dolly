# Slop leaves copies of a line longer than the row when it is edited

- STATUS: OPEN
- PRIORITY: 70
- TAGS: next,seed,terminal

**What was to be done, and what stopped it.** The owner found Every byte's terminal "too buggy" (26 December 2026). The worst fault
is Slop's: a command longer than the terminal's row falls apart when it is edited. Mending Slop rebuilds every image, so Every byte
works round it in its own terminal (`write` in `demos/every-byte/slate.mojo`), to go when Slop is mended.

**Seen** (26 December, build on 9600, Chrome 1280x800, 46 columns; Firefox the same)
- `echo aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd`, then Backspace three times: three more copies of the first row stand above.
- Ctrl+U on such a line leaves the copies. An insert in the middle and arrow-up to a long command copy it too.
- `/default/` does the same in a page 480 wide (`scratch-07/term/d-default.png`, pictures 2 and 3). In a wide window it needs a
  command longer than the window's row.

**Where.** `programs/slop.c`: `redraw_line` writes `\r\033[2K`, which clears the cursor's row only; `move_cursor` goes left and right by
columns as if the row had no end; Enter leaves the cursor in the middle of the line, so output goes over its later rows.

**Ways to do it**
1. Slop asks the terminal's columns (`dolly_terminal_columns`, which `show_completions` uses already), counts the rows between the prompt and the
   cursor, goes up so many, clears to the screen's end (`\033[J`) and writes prompt and line again; moves by row and column; goes to the
   line's end at Enter. In Slop only; no contract changes.
2. Each terminal does what Every byte does. One more thing for every terminal to know about one shell.

The first is right. A test: a pty of 40 columns, a line of 100 letters, Backspace, left, insert, Home, Enter, and the rows compared.
For the next version's batch: it changes the seed.
