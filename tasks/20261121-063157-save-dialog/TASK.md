# The save dialog stays open after a successful save, showing "Last saved…" until Escape

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: bug,sessions,0.1.9

Found while recording v0.1.8's session-travel video (2026-11-21): after Ctrl+Shift+S names
a save and the save succeeds, the dialog stays open, showing "Last saved…", until Escape or Close;
the video presses Escape. The status line already says how the save went.

## Done when

A save that succeeds closes its dialog, and a failed one keeps it open with the reason; a browser
test checks both in Chromium and Firefox.

## Closed (2026-11-25)

A save that succeeds closes its dialog; the status line says it was saved (`host/snapshot/ui.mjs`). A
failed one keeps the dialog open with "Save failed: …" and the reason. `test/session-save-browser.mjs`
opens the dialog with Ctrl+Shift+S, has the store refuse the first save (the dialog stays open with
the reason) and lets the second through (the dialog closes); it passes in Chromium and Firefox.
