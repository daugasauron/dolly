# A dolly GDK backend: GTK applications straight on the page, on display@0 and input@0

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: gtk,display,0.1.9

The owner (2026-11-23): "Regarding chromium, and dolly apps in general, ideally they can run both
'standalone' and also through X, using the same 'base'." 2026-11-24, asked whether a Dolly GDK
backend is worth writing: "Yes". The decision and what the GTK apps agent found are in
`tasks/20261123-132145-gtk-standalone`. The top priority for the desktop is that it is snappy.

Branch `feature/gdk-dolly` (tree `work/gdk`), from `integrate/0.1.9`.

## State (2026-11-24 evening)

**Mousepad runs from one package straight on the page and as a window on the X desktop, in
Chromium and Firefox** (`demos/gtk-apps/test/gtk-standalone-browser.mjs`, 2026-11-24 20:42, all
four passed: alone 14.5 s and 12.8 s, on X 8.0 s and 9.3 s). Alone (`GDK_BACKEND=dolly`, the
default image, no X server): its window fills the page, a click puts the caret, keys type,
Ctrl+S saves, the File menu opens over the text and Escape leaves the pixels as they were, as
does the Open dialog, Ctrl+A Ctrl+C puts the text in the browser's clipboard and Ctrl+V pastes the
browser's, Ctrl+Q gives the terminal back and the shell reads both lines in the file. On X
(`GDK_BACKEND=x11`, x11-desktop, twm): the same keys write and save the same line.

The morning's agent (Fable 5.2) wrote the backend and drew Mousepad with it in both browsers in
a development image. Its test failed at the file dialog because the box it watched is white before
and after (the text view, then the dialog's file list); it now watches the top of the page, where
the dialog's title is. The evening's (Opus 5.5) other changes: the clipboard finished, ISIG (below),
the test's fill check along the page's edges (a dark glyph of the text is not the page behind).

## What is built

- `demos/gtk/gdk-dolly/`: GDK 3's `dolly` backend, six C files (about 2,400 lines; Broadway's
  client side is some 5,000, its server 3,900 more). `gtk3-dolly.patch` adds it to GTK's build as
  upstream adds its own backends: an option, a line in `gdkconfig.h`, the backend's name in GDK's
  list. Nothing else of GTK changes.
- One `libgdk-3.a` holds both backends. A program chooses at its start: `GDK_BACKEND=dolly` or
  `x11`; without the variable GDK tries X first (it opens where `DISPLAY` names a server) and the
  page otherwise, so `mousepad FILE` in a terminal of an image without X is the page's.
- The backend is the window manager too. A normal toplevel that is no other's fills the page
  (GDK reports it maximized); a dialog or a window of fixed size floats, centred over its parent,
  with a title this backend draws (drag to move, a box to close); menus, tooltips and combo
  popups are where GTK puts them. Three layers: the windows that fill the page, the floating ones
  (a click on the main window does not bury its dialog), popups above all. A press raises a window
  and gives it the keys.
- Frames: each toplevel paints into its own cairo surface (GTK draws straight into it: the
  frame is composed after the paint, so no copy stands between); the backend keeps the page's
  frame and redraws only the damaged rectangles of it, from the windows that show there.
- Windows of the visual with alpha (GTK asks for it for menus and tooltips: shadows, round
  corners) are blended over what is under them. The reason is GTK's, not a wish for shadows:
  `gtk_window_supports_client_shadow` says yes for every display that is not X or Windows, and
  GTK then draws its menus with transparent margins, which were black without alpha.
- Input: a thread waits in `dolly_input_next_event` and wakes GLib's loop (input@0 has a call
  that waits, not a descriptor). Pointer grabs (implicit at a press, explicit for menus, with and
  without owner events), crossing between toplevels and focus are decided here as an X server
  decides them, since GDK's own event code expects that of a backend.
- Keys: the keymap starts as the US layout (a browser's `code` names the key's place) and learns
  each key's two levels from the records (`key` is what it writes), so that GTK's accelerators
  find the key that writes their letter on another layout.
- The CLIPBOARD selection is the page's clipboard (`clipboard@0`): when a widget takes it, the
  backend asks the widget for its text as another client would (a selection request, answered
  into a property) and writes that to the page; a request for it from a widget, when no widget of
  the program owns it any more (the page has other text), is answered from the page's text. Other
  selections (PRIMARY) stay inside the program.
- While it has the page, the program's terminal makes no signal of the interrupt key (ISIG off,
  given back at the display's close and at exit), as Xsdl and Godot's editor do: measured
  2026-11-24, with ISIG on the page made Ctrl+C a SIGINT and Mousepad ended at its Copy.
  Copy (Ctrl+A, Ctrl+C) put Mousepad's text in the browser's clipboard and Ctrl+V pasted the
  browser's text, in Chromium and Firefox (development image, `build/gdk-evidence/shot-*-clip-*.png`).

## Decisions

- **Every GTK 3 program names `display@0`, `input@0` and `clipboard@0`** (its executable carries
  the clients' records), also when it runs on X: that is what one build for both ways costs. The
  packages' recipes say so (`REQUIRES HOST`); an image that installs one declares them or has
  `nena@0` (default, x11-desktop and desktop have it, and amy enables what a package names).
- **clipboard@0, after all** (the morning's agent had first left it out): without it a copy stays
  in the program and a paste arrives as typed text, so a newline in it is Enter, which a dialog
  takes as its default button. On X the desktop's `x11-clipboard` bridges the page's clipboard
  already; standalone should not be less. With it a paste is the chord's keys (Ctrl+V) and the
  text is read, as GTK reads any selection.
- **No `touch@0` yet**: a touch is a pointer on the page already (input@0's pointer records).
- **A notch of the wheel is one GTK scroll step** (100 px in Chromium, 3 lines in Firefox), sent
  as a smooth event and as the steps made of it for widgets that take only those.
- **Settings: standalone and X read the same files.** GTK reads its settings.ini files on either
  backend; the dolly backend gives GTK no settings of its own (as no XSETTINGS daemon does on
  Dolly's X server). The desktop image's own settings (`/home/dolly/.config/gtk-3.0/settings.ini`)
  turn animations off; the default image and x11-desktop have none, so there GTK animates: an
  overlay scrollbar's fade is about 60 frames over a second (measured below), each a whole frame.
  With the desktop's settings.ini in the default image (`idle-probe.mjs SETTINGS=desktop`), the
  same click showed and hid the scrollbar in one frame each: the standalone path follows the
  setting. Decided, not yet built (see "Left"): gtk-runtime installs `/etc/gtk-3.0/settings.ini`
  and `/etc/gtk-4.0/settings.ini` with `gtk-enable-animations=0`, so every GTK program has the
  desktop's choice wherever it draws; a user's own settings.ini still overrides it.
- **The development image stays out of git.** `Dollyfile-gdk-dev` (GTK 3's source with GDK built,
  and Mousepad's build tree) lets a page compile the backend's files and link Mousepad again in
  about 25 s, against some 25 minutes for the packages; it is 565 MB and nothing in the catalog
  needs it, so it is not committed. It and its driver are in `build/gdk-evidence/`
  (`Dollyfile-gdk-dev`, `dev.mjs`: to build it, copy the recipe into `demos/gtk/` and describe
  it in that README's image list, as the build asks).

## Findings on the host modules (no change made)

- `display@0` takes a whole frame at every present (`WRITE_FRAME` must write every byte, in
  order). The backend composes only what changed, then hands over all of it: at 1600 by 900 that
  is 5,760,000 bytes copied into the client's buffer and again, in packets, into the kernel's,
  and the page copies and paints all of it again, for a caret's blink as for a full redraw. The
  X server presents through the same module, so the X desktop pays the same per frame. See
  "Cost of a whole frame" below for the measurement and the contract change proposed.
- `display@0` has no cursor of a program's own picture (GDK's `get_cursor_for_surface`): such a
  cursor is the page's arrow. mtPaint and Emacs draw their own.

## Measured: alone against X (2026-11-24, 20:46-20:56)

`demos/gtk-apps/test/gtk-apps-latency.mjs` with `APPS=mousepad`, `IMAGE=default` (alone, the dolly
backend) and `IMAGE=x11-desktop` (this tree's X server and twm), by turns, one run each, 1600 by
900, GTK's own settings in both (no `GTK_CONFIG`: overlay scrollbars and animations on, the caret
not blinking). Load average 9 to 10 on 16 processors. First frame / settled, ms
(`build/gdk-evidence/latency-1.log`):

| | Chromium alone | Chromium X | Firefox alone | Firefox X |
|---|---|---|---|---|
| a key | 16 / 425 | 13 / 441 | 8 / 1198 | 7 / 633 |
| a wheel notch | 20 / 1028 | 29 / 1033 | 19 / 1011 | 17 / 1017 |
| a menu, by a press | 32 / 32 (1 frame) | 38 / 50 (2) | 28 / 28 (1) | 30 / 37 (2) |
| a menu's next item, Down | 18 / 851 | 17 / 836 | 11 / 779 | 12 / 809 |
| the pointer onto a menu's item | 24 / 1014 | 19 / 259 | 17 / 1022 | 14 / 248 |
| five idle seconds, frames | 60 | 21 | 60 | 21 |

- **The first frame is the same both ways**, within a run's noise: this tree's X server
  (`integrate/0.1.9`, the desktop agent's input thread and second copy) answers in about one
  animation frame already, as the backend does. A menu is whole in its first frame alone, where X
  shows it in two; nothing else measured differs by more than a few milliseconds.
- **The long settled times are GTK's animations, both ways** (overlay scrollbars that appear and
  fade, the menu's): not the backend's. What changes in each frame, measured alone
  (`build/gdk-evidence/idle-probe.mjs`): after a click, a 3 by 40 box at the right edge (the
  overlay scrollbar) for one second at 60 frames a second, some of them unchanged pixels; idle
  with GTK's defaults, the caret's 1 by 17 box twice a second.
- **Alone presents every frame GTK paints; X coalesces them** (21 frames for 60), which is
  smoother but costs: each present hands over the whole frame (5.8 MB at 1600 by 900) for a
  3 by 40 change, the `display@0` finding above, now with its rate: about 60 such copies a second
  while a scrollbar fades.

## Cost of a whole frame (2026-11-24, 21:05-21:20; for the integrator's decision, no change made)

Mousepad alone at 1600 by 900 (a 5,760,000-byte frame) on a long file, GTK's own settings (the
caret blinks, animations on), the development image with timing compiled in (`dev.mjs`
`PROFILE=1`, `steps-cost.mjs`, `cost-summary.py` in `build/gdk-evidence/`). Idle: ten seconds
untouched. Active: thirty wheel notches, twenty-five keys, a menu opened five times and walked
down. Per present, in the program: composing the damaged rectangles, and handing over (begin,
the whole frame's copy in packets, present). Load average 5 to 7.

| | presents | per second | damage, median | compose, median | hand over, median (max) |
|---|---|---|---|---|---|
| Chromium idle | 13 in 7.2 s | 1.8 | 51 px (the caret, 3 by 17) | 0.01 ms | 1.15 ms (1.60) |
| Firefox idle | 13 in 7.2 s | 1.8 | 51 px | 0.00 ms | 0.98 ms (1.42) |
| Chromium active | 335 in 14.8 s | 22.6 | 5,214 px (the scrollbar, 6 by 869) | 0.02 ms | 1.34 ms (4.17) |
| Firefox active | 359 in 15.5 s | 23.2 | 5,214 px | 0.02 ms | 1.00 ms (3.70) |

The page's side of each present, measured apart with the same operations
(`build/gdk-evidence/paint-bench.mjs`: `host/display/display.mjs`'s copy out of memory, its loop
setting each pixel's alpha, `putImageData`, in a Worker on an OffscreenCanvas, 1600 by 900):
0.70 ms in Chromium (copy 0.20, alpha 0.40, putImageData 0.20), 1.0 ms in Firefox (its timer's
1 ms grain). So a present of a 51-pixel caret costs about 1.2 ms in the program and 0.7 to 1 ms
on the page, where composing it took 0.01 ms: some hundred times the work. By the code (not
measured one by one), the whole frame is copied about four times on its way into the kernel's
buffer (the backend's frame into the client's buffer, into each packet, across the process's
boundary, into the buffer: `host/display/client.c`, `kernel.c`) and twice on the page, some
30 MB a present. Active, the same 2 ms or so for each of 23 presents a second, some 46 ms of each
second. At 2560 by 1440 the frame is 2.6 times larger.

**Smallest contract that would serve:** a present that names the rectangles that changed since
the frame before (one bounding rectangle would do for most: a caret, a scrollbar, a menu's
item). `WRITE_FRAME` would carry only those rows' spans; the kernel, keeping its two buffers,
would copy the rest from the buffer shown into the one being written (or the module keeps one
buffer and a dirty rectangle); the page would copy and paint only the rectangle
(`putImageData`'s dirty-rectangle arguments). Old programs keep working: a present that names no
rectangle is the whole frame. What this backend has today for it: `display->damage`, the region it
composed, at every present.

Every present follows a GTK paint: none in the idle runs came from anything else, and at most
one of the active ones (a window mapped or focused).

What the backend can do without a new contract, measured in the development image and not yet
committed (see "Left"): not hand over a paint that leaves every pixel as it was (a caret drawn
where it was, a scrollbar at the same step); composing then says whether any pixel changed, and
a frame is handed over anyway while the page may show something else (the first, after another
program had the page, after a resize). The same runs with it: 66 of 369 presents active in
Chromium and 59 of 361 in Firefox were such (18%), and 1 of 13 idle in each; Mousepad started,
scrolled, typed, opened menus, saved and quit in all four.

## Left

As of the overnight checkpoint (2026-11-24, 21:25), in order:

1. **Two changes measured but not yet in a package test**, set aside in `build/gdk-evidence/`
   because the build that would test them was stopped for the checkpoint:
   `wip-skip-unchanged.patch` (the backend: an unchanged frame is not handed over; and the gtk
   README's line for gtk-runtime) and `wip-Dollyfile-gtk-runtime` (the recipe with
   `/etc/gtk-3.0/settings.ini` and `/etc/gtk-4.0/settings.ini`, `gtk-enable-animations=0`; its pins
   are stale, `npm run image` repins). Apply both, build gtk3, gtk-runtime and Mousepad, pass
   `gtk-standalone-browser.mjs` in both browsers, check with `idle-probe.mjs` (no settings) that a
   click shows the scrollbar in one frame, commit.
2. **The other GTK 3 programs alone**, each with a smoke test. Their packages (PCManFM, Evince,
   galculator, GPicView, NetSurf, Geany, mtPaint, and Emacs GTK) and the images that install
   gtk-runtime (desktop, donna, ghostty-gtk) are pinned to the new gtk3 and not rebuilt in this
   tree; a round builds them. Their recipes name `display@0`, `input@0` and `clipboard@0`, as
   their executables will. `build/gdk-evidence/explore-apps.mjs` starts each alone and takes
   screenshots at its start, after F10 and after a right click, to choose each one's smoke test.
   Then their man pages, which say "for an X server", say both, as Mousepad's does.
3. **Emacs GTK cannot be alone as it is built**: its configure has `--with-x
   --with-x-toolkit=gtk3` (`demos/gtk-apps/prepare-emacs-gtk.sh`), so it draws with Xlib on an X
   display and GDK's backend is not used. Alone would need Emacs's pure GTK build (`--with-pgtk`),
   a different configuration, which upstream supports on GDK's backends and does not recommend on X.
4. More runs of the latency measurement on a quiet machine (one run each here, load 9 to 10).
5. GTK 4: a backend for GDK 4 (Broadway's is 8,162 lines; GDK 4's surfaces, draw contexts and
   toplevel/popup interfaces differ from GDK 3's). Its sources are extracted for reading in
   `build/gdk-evidence/gtk4-src/`.
6. The display@0 contract change above: the integrator's and owner's decision.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): GTK applications straight on the page (`gtk-standalone-browser` passed in the round); GTK 4's backend is `20261124-141405-gdk4-dolly`.
