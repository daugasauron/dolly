# Reading the terminal's text drags through the program that has the screen (page)

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: page,input,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`visibleTerminalText()` (`page/terminal-text.mjs`) selects every cell with pointer records: a press at the top left, a move to the
bottom right, a release. While a program holds the input, those records are the program's. No selection comes back, so it tries
four times in about 4 s, then throws.

Seen on 25 December 2026: the landing's window calls it when a demo has drawn nothing about 4 s after `ready` (`demoEnds()`,
`site/windows.mjs`). On a slow start the machine's hall got the drag: the room turned to its limit and the terminal was out of the
picture. By hand on 9433 at 1036x650 it happens in both calls tried, one at `ready` and one with the hall there; `leased()` was
true at each of the presses (`scratch-07/log/x-early1.log`, `x-hall1.log`).

Wish: `visibleTerminalText()` sends nothing while `inputTransport.leased()`, looks again before each try and before the move, and
says so (an empty text or an error of its own) instead of trying on. Best would be to read the cells without the pointer: then no
program can get a record nobody made, and a visitor's own selection stays.

The front page's side (not reading before the program has drawn) is with agent 08.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
