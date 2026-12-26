# Ctrl+Shift+S saves the session, so no program can have it for Save As

- STATUS: CLOSED
- PRIORITY: 30
- TAGS: snapshot,keys,parked

- Where an image has `snapshot@0`, the page takes Ctrl+Shift+S (`host/snapshot/ui.mjs`) and opens its own save dialog. A program that uses
  the key for Save As, such as Mousepad, never gets it, and until the page's dialog is closed no other key reaches the program either.
- Found on 23 December by swarm agent 07: a script pressed it in Mousepad, and F10 to close then did nothing for 20 seconds. The same on
  v0.1.11 and with the dialog keys fix. The cause is read from the code; nobody has looked at the dialog on the screen.
- Save As in the program's menu still works. To decide: keep the key and say so in the guide, or give the page's save another key.
- Not a fault: v0.1.11 too returns status 1 when Mousepad is closed while its Save As dialog is open (3 of 3).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
