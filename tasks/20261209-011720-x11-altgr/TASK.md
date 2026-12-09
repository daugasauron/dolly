# On the X desktop, AltGr+W on a Windows layout may close a window

- STATUS: OPEN
- PRIORITY: 90
- TAGS: input,x11,0.1.11

Moved from `20261204-211448-craft-close-chord-altgr`, closed on 9 December 2026 for the page.
Browsers on Windows send AltGr as Ctrl+Alt, with a ControlLeft keydown before it. On the page,
`host/input/input.mjs` reports AltGraph (64) and leaves out Ctrl and Alt, so AltGr+W types and does
not close a craft app. On the X desktop the page's records reach the X server, and
`demos/x11/x11-window/x11-window.c` builds a window's modifiers from X state, where that earlier
ControlLeft still holds Control: AltGr+W there probably closes a window, as IceWM's Ctrl+Alt+W
does. Not measured.

Done when AltGr+W types on the X desktop with a Windows layout's events (Ctrl and Alt with
AltGraph), in a test, and Ctrl+Alt+W still closes a window.
