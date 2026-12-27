# A failed program's message is missing from Firefox's console

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: page,firefox,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`page/process-supervisor.mjs`, `#fail`: `console.error(detail.stack ?? detail.message)`. Chrome's `stack` begins with the
message; Firefox's holds only the frames. So Firefox prints three lines of the page's own code, and neither the process's
number nor the reason nor the program's own stack, which came in the message.

Seen on 26 December 2026, 02:33, Firefox, every-byte 28cdce9c8 ending by a failed list check
(`scratch-07/eb-test-serve-07-bytes7-firefox-3.log`, line 172). The program's stderr has the short line in both browsers.

Wanted: message and stack both, in every browser. Found by 07; nothing changed for it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
