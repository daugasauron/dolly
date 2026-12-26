# A finger's tap is not told to a program on the terminal

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: phone,terminal,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

A program that asks the terminal for the mouse (`ESC[?1000h`) gets a mouse's click but not a finger's
tap: `endFinger` in `host/input/input.mjs` opens the phone's keyboard and reports no press. Seen on 25
December in Chrome with a touch sent by the test: "Tap to start again" on the terminal did nothing.
Where the program has asked for the mouse, a tap could be its click (as `programHasMouse` has it for the
other buttons). The deep hedger does without: it starts again by itself.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
