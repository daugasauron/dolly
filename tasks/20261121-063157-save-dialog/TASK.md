# The save dialog stays open after a successful save, showing "Last saved…" until Escape

- STATUS: OPEN
- PRIORITY: 90
- TAGS: bug,sessions,0.1.9

Found while recording v0.1.8's session-travel video (2026-11-21): after Ctrl+Shift+S names
a save and the save succeeds, the dialog stays open, showing "Last saved…", until Escape or Close;
the video presses Escape. The status line already says how the save went.

## Done when

A save that succeeds closes its dialog, and a failed one keeps it open with the reason; a browser
test checks both in Chromium and Firefox.
