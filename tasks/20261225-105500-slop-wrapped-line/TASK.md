# Slop's line editor repeats a line longer than the terminal is wide

- STATUS: OPEN
- PRIORITY: 90
- TAGS: slop,core,next-round

A command line that has wrapped onto a second row is written again below itself at each Backspace, arrow in the middle of it or
history step. `redraw_line` (programs/slop.c) goes to the start of the present row and clears that row alone (`\r\033[2K`), then
writes the prompt and the whole line; `move_cursor` moves left by columns, which ends at the row's edge. Seen in cher's terminals,
which are half a screen wide, 25 December.

The mend: remember on which of the line's rows the cursor stands, from the terminal's width and the prompt's; go up that many,
clear to the end of the screen (`\033[J`), write, and place the cursor by row and column. Width 0 (no terminal size) stays as it is.

Slop is part of the seed: every image is rebuilt, so it goes with a core round and not alone.
Done when a test on a terminal of 20 columns types 50 characters, takes 10 back and moves into the middle, and the screen holds the line once.
