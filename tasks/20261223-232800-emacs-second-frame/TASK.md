# Emacs: a second frame covers the first, and closing it leaves one without keys

- STATUS: CLOSED
- PRIORITY: 40
- TAGS: emacs,x11,clipboard,parked

- Seen by agent 07 on 0.1.11's Emacs (23 December), while measuring it before a build on GTK alone: a second frame lies on top of the first;
  after `C-x 5 0` the frame that is left is small and takes no more keys. Text copied in Emacs does not reach Dolly's clipboard.
- Not tried on 0.1.12, whose fix for keys in dialogs may change the second part.
- `swarm/x11-emacs-pgtk` (Emacs without X) may replace the X build; its test covers the same three things.
- Done when a second frame can be seen, used and closed, and a copy reaches the clipboard, in Chrome and Firefox.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
