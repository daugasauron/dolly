# Copy and paste in GridCraft, WordCraft and DeckCraft, on their pages and on the X11 desktop

- STATUS: CLOSED
- PRIORITY: 450
- TAGS: clipboard,craft,x11,owner

Owner (2026-12-05, "very importantly"): "for word/grid/deck craft - including in X11 - copy paste
needs to work. This is high priority." Then (about 10:10): in GridCraft copy and paste work
"inside Dolly", but the copy does not reach the system clipboard.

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

- `ac83fc980` and `6bcdab500` (images: x11-window, every Craft app and zenity): `x11-window` gets X's
  CLIPBOARD as text, `x11_window_clipboard_write` and `x11_window_clipboard_read`: a connection
  and an unmapped window of its own and a thread that owns and serves the selection (TARGETS,
  UTF8_STRING, STRING, TEXT, text/plain) and answers a read (two seconds at most). arboard's
  Dolly platform (`demos/craft/config/patches/arboard.patch`) uses it where DISPLAY names an X
  server, as the winit platform opens its window there; `x11-clipboard` then joins it with the
  page's as it does Ghostty's. Checked natively against Xvfb with xclip: a write is read by
  xclip, an xclip copy is read, and a selection another client takes is read from it.
- `abd5d979b` (same images), from a review: an error on the clipboard's connection (BadWindow
  from a requestor gone before its answer) no longer reaches Xlib's default handler, which
  ended the program (measured: the check program exited 1); an answer in parts (INCR) is read
  (6 MiB from xclip, whole); each read names its own property among four, so a late answer is
  not the next read's; XPending is the thread's last call before its wait and a caller wakes it
  through a pipe, since sending may read events where poll() does not see them (in Dolly one
  read of two timed out after the selection passed to x11-clipboard; none in three runs since).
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
- x11-window's clipboard in Dolly, before any image: in a default session with threads@0,
  clipboard@0, audio@0 and touch@0, amy installed cc, libdolly-display, x11-window,
  xorg-server and x11-clipboard; the new x11-window.c and a check program, compiled there with
  `-pthread`, ran beside Xsdl and x11-clipboard: its write reached the page (`copied`) and a
  paste beside Dolly gave it; the page's paste (Ctrl+V) was read back through x11-clipboard
  (headless Chrome). Without `-pthread` the first call was EAGAIN (header says so,
  `6bcdab500`). After `abd5d979b`: three runs, each read right.
- Native checks against Xvfb after `abd5d979b`: a requestor that destroys its window before
  the answer leaves the owner serving (exit 1 without the handler); a 6 MiB INCR answer whole
  in nine runs alone and nine of ten beside another reader (the tenth ETIMEDOUT while xclip
  served that reader). xclip -i forks, and `timeout` does not end the child: stray owners
  from earlier runs gave one short read before they were stopped.
- Reproduction screenshots: `build/clipboard-evidence/desktop-gridcraft-{chromium,firefox}*.png`
  (the log screenshot shows arboard's failure).

## Done when

In Chrome and Firefox, without grants or testing preferences: on each Craft app's page and in
its X window on the desktop, a copy pastes beside Dolly, within the app, and text copied
outside pastes in; on the desktop also between two Craft apps and between a Craft app and
Ghostty; each by a browser test.

## Closed (2026-12-05 14:50, `fix/clipboard` on round 6's images)

Done when holds. x11-window, zenity, GridCraft, WordCraft, DeckCraft and their routes were
built with the fix (`b628ecbe5` pins them; Godot's, Blender's and PhotoCraft's pins follow
x11-window's and round 7 builds them). Without grants or testing preferences, in Chrome and
Firefox:

- `demos/desktop/test/desktop-clipboard-browser.mjs` (`a5d1bfcf8`) passed in both: in X
  windows, GridCraft's range reached the browser and pasted within GridCraft, the browser's text
  and a word Ghostty copied pasted into GridCraft, GridCraft's copy pasted into WordCraft, a line
  WordCraft copied reached the browser, Ghostty's shell and GridCraft, and the browser's text
  pasted into a DeckCraft slide, each read back by copying it again
  (`build/clipboard-evidence/desktop-clipboard-{chromium,firefox}.log`).
- The page tests by keys alone passed in both: `gridcraft-gpu-browser.mjs`,
  `wordcraft-gpu-browser.mjs` and `deckcraft-gpu-browser.mjs` (`e5b919bc5`)
  (`*-test-*-r6*.log`). WordCraft's first Firefox run timed out before its window showed
  (no frame in 180 s, before any clipboard step) and passed when run again.

Not done: Godot in an X window keeps a clipboard of its own on the desktop (it still asks for
`clipboard@0`, which x11-clipboard holds); it can use x11-window's as the Craft apps do.
