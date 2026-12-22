# A dialog in a window of its own gets no keys in the workspace

- STATUS: OPEN
- PRIORITY: 85
- TAGS: cher,workspace,0.1.12

- In the workspace a program of X runs alone on an X server in a window of cher's. Its first window is given the keys; a dialog that
  opens later in its own window is not (`/usr/share/cher/run`, `fit`). Once such a dialog has had the keys and closes, the program gets
  none either. Seen by swarm agent 07 with GridCraft's save question, which ignored Enter; by the cause, WordCraft, DeckCraft and
  the GTK programs have it too. Code of v0.1.11. The mouse should work; not tried on these dialogs.
- Fix on `swarm/company-x-dialog-keys` (86cc5034d): `x-focus`, 51 lines of C in xdotool's package, gives each new window the keys and
  gives them back after it. No core change. Not built or run yet.
- Done when its browser test (Mousepad's Save As) fails on the released build and passes ten times in each browser on the fix.
