# A dialog in a window of its own gets no keys in the workspace

- STATUS: CLOSED
- PRIORITY: 85
- TAGS: cher,workspace,0.1.12

- In the workspace a program of X runs alone on an X server in a window of cher's. Its first window is given the keys; a dialog that
  opens later in its own window is not (`/usr/share/cher/run`, `fit`). Once such a dialog has had the keys and closes, the program gets
  none either. Seen by swarm agent 07 with GridCraft's save question, which ignored Enter; by the cause, WordCraft, DeckCraft and
  the GTK programs have it too. Code of v0.1.11. The mouse should work; not tried on these dialogs.
- Fix on `swarm/company-x-dialog-keys` (7ae8ab608): `x-focus`, a small C program in xdotool's package, gives each new window the keys
  and gives them back after it, and brings a window larger than the screen inside it (Save As had its button cut off). No core
  change; seven images. Its test stops at "the keys in Save As" on the released code, once in each browser, and passes ten times
  in each on the fix. A dialog from a dialog, a menu, a tooltip and closing with a dialog open were right by hand, once, in Chrome.
- Not explained: closing Mousepad once took more than 20 seconds, not again in 25 closings.
- GridCraft's save question in the workspace, with the fix: Enter saved the copy, the original kept its bytes, and the keys went back
  to GridCraft (once, Chrome).
- Done when its browser test (Mousepad's Save As) fails on the released build and passes ten times in each browser on the fix.

Closed, 27 December 2026. In the release: `swarm/company-x-dialog-keys`.
