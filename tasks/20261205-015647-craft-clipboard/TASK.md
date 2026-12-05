# Copy and paste in GridCraft, WordCraft and DeckCraft, on their pages and on the X11 desktop

- STATUS: OPEN
- PRIORITY: 450
- TAGS: clipboard,craft,x11,owner

Owner (2026-12-05, "very importantly"): "for word/grid/deck craft - including in X11 - copy paste
needs to work. This is high priority." Then (about 10:10): in GridCraft copy and paste work
"inside Dolly", but the copy does not reach the system clipboard.

## State (2026-12-05 10:57)

The pages work in both browsers, measured the user's way. On the desktop nothing a Craft app
copies left it and nothing came in; the fix is written and committed on `fix/clipboard`
(`ac83fc980`, needs the images of x11-window and the Craft apps), its C part checked against a
real X server, not yet in an image. Left: rebuild on round 6's images, run
`demos/desktop/test/desktop-clipboard-browser.mjs` (to be added from the draft) in both
browsers, DeckCraft's page test by keys alone, then close.

## Reproduction

The user's path, no test grants: Chrome 156 (`--ozone-platform=x11`, Vulkan) and the installed
Firefox 159, windows on Xvfb `:148`, no clipboard permission granted, no
`dom.events.testing.asyncClipboard`. Keys pressed on the X server (XTEST, a scratch `xkey`
tool), the OS clipboard (`:148`'s CLIPBOARD) set and read from outside the browser with
`xclip -selection clipboard`. Which branch the page's `clipboard-copy` handler took was read
from `data-clipboard-copy` with `navigator.userActivation.isActive` and `document.hasFocus()`
at that moment. Before every run the OS clipboard held `SENTINEL-OS`.

Before the fix (round 5's images, main's page code):

| Where | Path | Chrome | Firefox |
|-------|------|--------|---------|
| /gridcraft-sales/ | app → OS (Ctrl+C) | works: `copied`, 30 ms after the key, active | works: `copied`, 20 ms, active |
| /gridcraft-sales/ | within the app (Ctrl+V) | works | works |
| /gridcraft-sales/ | OS → app | works | works |
| /wordcraft-handbook/ | app → OS, within, OS → app | works (`copied` 56 ms) | works (`copied` 13 ms) |
| /deckcraft-aurora/ (9075) | app → OS, OS → app | works (`copied` 27 ms) | works (`copied` 15 ms) |
| /desktop/, GridCraft from Ghostty | app → OS | fails: no copy reaches the page | fails |
| /desktop/, GridCraft | within the app | seems to work: egui's own clipboard | same |
| /desktop/, GridCraft | OS → app | fails: pastes the app's last own copy | fails |
| /desktop/, Ghostty | Ghostty → OS (Ctrl+Insert) | works: `copied`, active | works: `copied`, active |
| /desktop/ | Ghostty → GridCraft | fails | fails |
| /desktop/ | GridCraft → Ghostty | fails: Ghostty pastes its own last copy | fails |

The desktop's rows are exactly what the owner saw: inside the app it works, nothing reaches
the system clipboard. On GridCraft's page Playwright's own keys gave the same as XTEST's.

## Cause

On the desktop `x11-clipboard` holds `clipboard@0` from the session's start, as it must to join
X's CLIPBOARD with the page's. A Craft app in an X window is not its descendant, so arboard's
Dolly platform got `EBUSY` from `dolly_clipboard_acquire` and reported
`ClipboardNotSupported`; GridCraft logged "egui_winit::clipboard: Failed to initialize arboard
clipboard" and "HTML clipboard unavailable", and egui fell back to a clipboard of its own,
inside the process. The app was not an X selection client at all. Godot's display server has
the same gap on the desktop (its own clipboard there); it is not a Craft app and is left.

## Fix

- `ac83fc980` (images: x11-window, every Craft app and zenity): `x11-window` gets X's
  CLIPBOARD as text, `x11_window_clipboard_write` and `x11_window_clipboard_read`: a connection
  and an unmapped window of its own and a thread that owns and serves the selection (TARGETS,
  UTF8_STRING, STRING, TEXT, text/plain) and answers a read (two seconds at most). arboard's
  Dolly platform (`demos/craft/config/patches/arboard.patch`) uses it where DISPLAY names an X
  server, as the winit platform opens its window there; `x11-clipboard` then joins it with the
  page's as it does Ghostty's. Checked natively against Xvfb with xclip: a write is read by
  xclip, an xclip copy is read, and a selection another client takes is read from it.
- `d7464f5c2` (no image): the tests copy and paste by keys alone. `test/browser.mjs`'s
  `copyBesideDolly` and `pasteBesideDolly` use a field of the page outside Dolly's element
  (native Ctrl+C and Ctrl+V, which need no permission, headless too). GridCraft's and
  WordCraft's GPU tests drop Chromium's grants and Firefox's testing preference and also paste
  the app's own copy within it; the desktop test drops Firefox's preference.

## Evidence

- Page tests by keys alone, on round 5's images: `gridcraft-gpu-browser.mjs` and
  `wordcraft-gpu-browser.mjs` passed in Chrome and Firefox (`build/clipboard-evidence/`
  `{gridcraft,wordcraft}-test-{chromium,firefox}.log`); `desktop-browser.mjs` (headless, Ghostty's
  paste and copy, amy-gui's field) passed in both (`desktop-test.log`).
- Reproduction screenshots: `build/clipboard-evidence/desktop-gridcraft-{chromium,firefox}*.png`
  (the log screenshot shows arboard's failure).

## Done when

In Chrome and Firefox, without grants or testing preferences: on each Craft app's page and in
its X window on the desktop, a copy pastes beside Dolly, within the app, and text copied
outside pastes in; on the desktop also between two Craft apps and between a Craft app and
Ghostty; each by a browser test.
