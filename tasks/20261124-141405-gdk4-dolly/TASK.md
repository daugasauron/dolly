# GTK 4 straight on the page: a dolly GDK backend for GTK 4, for Ladybird's window

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: gtk,display,0.1.9

The owner (2026-11-23): "dolly apps in general, ideally they can run both 'standalone' and also
through X, using the same 'base'." 2026-11-24 22:45: "Ladybird is now the highest focus!"
Ladybird's front end is its GTK 4 one (`UI/Gtk`: GTK 4 and libadwaita); through GTK 4's X11
backend it is a window on the X desktop, and straight on the page it needs GDK 4's own `dolly`
backend, the GTK 3 one's sibling (`tasks/20261123-230512-gdk-dolly`, `demos/gtk/gdk-dolly/`).

Branch `feature/gdk4-dolly` (tree `work/gdk4`), from `feature/gdk-dolly` `715443db4`.

## State (2026-11-25 02:30)

**One gtk4-check package runs straight on the page and as a window on the X desktop, in Chromium
and Firefox** (`demos/gtk/test/gtk4-standalone-browser.mjs`, passed at 00:33 and again at 02:24 on
the final gtk-build: alone 18.5 s and 20.8 s, on X 7.1 s and 21.2 s). gtk-build builds GTK 4 with
GDK's X11 and dolly backends (`gtk-dolly.patch`); `gtk4-check` (`demos/gtk/gtk4-check/`) is a GTK 4
and libadwaita window of the widgets and controllers Ladybird's front end uses. Alone
(`GDK_BACKEND=dolly`, the default image, no X server): its window fills the page; its view marks
a click, two keys and a wheel notch; its menu opens over the view and a press outside closes it,
leaving the pixels as they were, as the alert dialog's Cancel does; the location entry takes keys
and Enter, Ctrl+A Ctrl+C puts its text in the browser's clipboard and Ctrl+V pastes the
browser's; the menu makes the window fullscreen and back and quits, and the shell reads the
program's lines in order. On X (`GDK_BACKEND=x11`, x11-desktop, twm): the same view marks a click
and a key, and the program writes that its display is `GdkX11Display`.

The images built over this gtk-build pass their demos' tests in Chromium and Firefox (02:22 to
02:28, `build/gdk4-evidence/demo-1-*.log`): `gtk-standalone-browser.mjs` (Mousepad alone and on X,
GTK 3's backend), `gtk-apps-browser.mjs` (the GTK 3 applications on x11-desktop) and
`x11-browser.mjs`. Ghostty, Donna and the desktop wait for the integration round (Findings).

The development session (`build/gdk4-evidence/dev.mjs`, `Dollyfile-gdk4-dev`, not committed, as GTK
3's) showed besides: the tooltip, hover and Down in the menu, a toast, a new tab, the file and
colour dialogs (floating toplevels with this backend's title, moved by it and closed by its box)
and a smaller page laid out again, in both browsers (`shot-*`, `dev-r5.log`, `dev-f1.log`).

## Design (the GTK 3 backend's, on GDK 4's surfaces)

- The backend is the window manager. A toplevel that is no other's, not modal and resizable is
  the program's main window and fills the page; GDK reports it maximized (GTK drops its shadow
  and round corners). Others float, centred over their parent. A popup (menu, popover, tooltip)
  is where its layout puts it on its parent (GDK's popup layout helper, the page as bounds).
  Three layers: filling toplevels, floating ones, popups.
- A toplevel GTK decorates itself (`decorated` false: a header bar, as every libadwaita window)
  gets no title of the backend's; one it does not (GtkFileChooserDialog here) gets the GTK 3
  backend's title, which moves it and closes it. GTK's own header bar moves a floating window
  (`begin_move`); its release still goes to GTK, which had the press.
- Capabilities: fullscreen alone. The main window has no other size than the page's, and the
  page cannot minimize it.
- GSK draws with its cairo renderer (the display names it: `gsk-renderer` is `cairo`; no GL).
  Each surface's buffer is the cairo surface GSK paints into, after clearing what it paints
  again; the page's frame is composed of the buffers where they changed (from the highest
  opaque one down, then blended upwards), and handed to `display@0` only if a pixel changed
  (the GTK 3 backend's measured `wip-skip-unchanged` idea, from the first frame). One present
  after the paints of a turn of the main loop.
- Input as an X server decides it: the pointer's events go to the surface it is over, or to the
  one a button was pressed in while one is held; GDK 4's seat grab (an autohide popup's) takes
  those over none of the program's surfaces, so a press outside a menu reaches GDK's own
  autohide check. Crossings are always `GDK_CROSSING_NORMAL`: GDK counts a popup's pointer by
  them. Keys go to the toplevel that has them; GTK hands them to its popovers.
- Keys: GDK 3's keymap (US layout learning each key's two levels from the records), with GDK 4's
  translated and no-Caps-Lock keys in each event.
- A wheel notch is one smooth scroll in wheel steps (`GDK_SCROLL_UNIT_WHEEL`): GTK 4's
  controllers take both kinds from it.
- The clipboard is a `GdkClipboard` on `clipboard@0`: a local copy of text is written to the
  page; before a key with Ctrl (a paste's chord) the page's text, if another program copied it
  since, is claimed as the remote clipboard, read as `text/plain;charset=utf-8`.
- Drags return no drag (GTK is told none can begin), as in GDK 3's backend.
- gtk-build installs the clients of `display@0`, `input@0` and `clipboard@0`, and `gtk4.pc` names
  them: every GTK 4 program holds both backends, as every GTK 3 one does. gtk3 takes them from
  gtk-build now instead of installing its own.

## Measured: alone against X (2026-11-25, 02:10-02:21)

`demos/gtk-apps/test/gtk-apps-latency.mjs` with `APPS=gtk4-check` (the GTK 3 backend's probes), one
run each, 1600 by 900: alone (`IMAGE=default`, the dolly backend, GSK's cairo renderer), on X
(`x11-desktop`, twm; GTK chooses its renderer) and on X with `GSK_RENDERER=cairo` (the renderer
the dolly backend always uses). GTK's own settings but a cursor that does not blink, in both
(`settings.ini` for GTK 3 and 4). An image build (Ghostty's) ran beside them; the load average is
each run's. First frame / settled, ms (frames) (`build/gdk4-evidence/latency-2-*.log`,
`latency-table.py`):

| | Chromium alone | X | X, cairo | Firefox alone | X | X, cairo |
|---|---|---|---|---|---|---|
| load average | 2.4 | 3.3 | 3.8 | 9.0 | 9.7 | 7.2 |
| start | 93 / 375 (2) | 115 / 437 (6) | 101 / 484 (8) | 10 / 863 (3) | 3 / 677 (9) | 17 / 495 (6) |
| a key | 16 / 19 (1) | 6 / 14 (1) | 16 / 19 (1) | 13 / 15 (1) | 11 / 15 (1) | 12 / 21 (1) |
| a wheel notch | 20 / 33 (1) | 21 / 35 (1) | 24 / 35 (1) | 11 / 16 (1) | 13 / 20 (1) | 8 / 22 (1) |
| the pointer onto a widget | 30 / 203 (11) | 29 / 232 (13) | 29 / 247 (13) | 32 / 212 (11) | 29 / 245 (13) | 31 / 237 (13) |
| a menu, by a press | 24 / 224 (13) | 12 / 246 (14) | 14 / 254 (14) | 23 / 225 (13) | 15 / 269 (14) | 10 / 251 (14) |
| a menu's next item, Down | 14 / 19 (1) | 14 / 14 (1) | 15 / 23 (1) | 14 / 15 (1) | 14 / 29 (1) | 13 / 26 (1) |
| the pointer onto a menu's item | 15 / 19 (1) | 15 / 18 (1) | 14 / 15 (1) | 17 / 20 (1) | 22 / 23 (1) | 23 / 24 (1) |
| five idle seconds | 0 frames | 0 | 0 | 0 | 0 | 0 |
| thirty notches in a second | 30 frames | 30 | 30 | 30 | 30 | 30 |

- **A key, a wheel notch, Down in a menu and the pointer onto an item answer in one frame both
  ways**, within a run's noise (6 to 24 ms).
- **A menu by a press: the first frame comes about 10 ms later alone, and it is the menu.** On X
  the first frame is the button's pressed look and the menu follows in its own; alone the
  backend hands over once after the paints of a turn of GTK's loop, and the popover's first
  paint is in that turn (it shares its parent's frame clock). GTK 3's backend showed the same
  (one frame for a menu alone, two on X). Settled sooner alone in every row that animates.
- **Nothing is handed over idle** (0 frames in five seconds, as on X with no blinking cursor),
  and a notch that changes pixels is one frame each way.
- The first run of the night (`latency-1-*`) is not counted: gtk4-check's scroll mark was drawn
  where it was, which the backend rightly does not hand over (no frame), and the probe typed
  `GSK_RENDERER` without its capitals on X (fixed in both).

## Findings

- **Every program linked over this gtk-build names `display@0`, `input@0` and `clipboard@0`**
  (GDK's list of backends refers to the dolly one, whose clients carry their records): Ghostty's
  and Donna's recipes declare them now (`72d30e947`, `e8b12dbbb`), Ladybird's will.
- **The clients live in Dolly's process sysroot** (`/usr/lib/dolly/process`), which cc searches
  and Zig's linker does not: Ghostty's `zig build` stopped at "unable to find dynamic system
  library dolly-display" (`build/image-logs/ghostty-gtk.log`, 2026-11-25 01:10). `gtk4.pc` names
  the directory (`-L`) beside the three libraries, for Zig and Rust as for cc.
- **Ghostty's and Donna's images are left for the integration round**, which builds without the
  slot's cap (the coordinator, 2026-11-25 02:22). Donna's Cargo build peaks at about 7.5 GB
  (`work/integrate-018`'s log: 7,549 MiB), over a build slot's 6 GB, and crashed its tab here at
  01:12. Ghostty's peaks at 5.9 to 6.1 GB in other trees' logs (5,914 to 6,052 MiB), at the cap:
  here its first build went as far as its link (the library path above), its next two crashed
  their tab at 4.5 GB sampled (01:55, 02:13). The desktop image, which installs Ghostty, waits with
  it. Their recipes' three host lines (`72d30e947`, `e8b12dbbb`) and the `-L` above wait for that
  round's build and their tests (`demos/ghostty-gtk`, `demos/donna`, `demos/desktop`).
- GTK 4's file chooser lists a folder's files with their sizes and types without GTK 3's interim
  `statx` and `sigaction` wrappers (`build/gdk4-evidence/shot-chromium-files.png`, linked
  without them): the GTK 4 package of this work carries none.
- At its start GTK 4 asks GModule for the program itself (`g_module_open (NULL)`, its check
  against GTK 2 or 3 in the same process), which a static Dolly program has not: three
  `GModule-CRITICAL` lines on standard error, on either backend. No effect.
- **Keys a browser takes first** (the owner, 2026-11-24: Escape and F11 are tricky; the measured
  table is `demos/desktop/README.md`'s): a real user's F11 goes to the browser (its fullscreen),
  as do Ctrl+T, Ctrl+N, Ctrl+W and, in Firefox, Ctrl+Q, and Escape where the browser is
  fullscreen. gtk4-check binds only what Ladybird's front end binds (Ctrl+T, F11, Ctrl+Q, as
  `BrowserWindow.cpp` has them) and reaches each from its menu too; the browser test sends none of
  those keys: a press outside the menu closes it, the dialog's Cancel the dialog, and the menu's
  items make the window fullscreen and back and quit.

## For Ladybird's front end

Built over this gtk-build, `pkg-config --libs gtk4` (and `libadwaita-1`) names the clients of
`display@0`, `input@0` and `clipboard@0`; the program's recipe declares those three
(`REQUIRES HOST`), and links as gtk4-check does
(`-Wl,--export=adw_get_resource -Wl,--export=adw_stylesheet_get_resource`, and librsvg's loader
for symbolic icons). It then chooses as it starts: `GDK_BACKEND=dolly` (or no `DISPLAY`) straight
on the page, `GDK_BACKEND=x11` on the X desktop. What its front end uses and gtk4-check checks:
AdwApplication, AdwApplicationWindow with a toolbar view, AdwHeaderBar with an entry as title,
AdwTabBar and AdwTabView, AdwBanner, toasts, AdwAlertDialog, GtkPopoverMenu, a popover with a
GtkListBox, GtkFileDialog, GtkColorDialog, tooltips, cursors by name, `gtk_window_fullscreen`, and
a view showing a GdkMemoryTexture made with an update region, with key, focus, click, motion
and scroll controllers.

## Left

1. **The integration round builds Ghostty, Donna and the desktop** without the slot's cap and runs
   their tests (`demos/ghostty-gtk`, `demos/donna`, `demos/desktop`): the three host lines of
   their recipes and `gtk4.pc`'s `-L` are untested there.
2. **Ladybird's front end links over this gtk-build** (its agent, once its browser builds), with
   the three host lines; then it is drawn straight on the page as gtk4-check is.
3. More runs of the measurement on a quiet machine (one run each here, an image build beside).
4. Not there, as in GTK 3's backend: drags between windows, a cursor of a program's own picture,
   resizing a floating window by its edge (GTK's `begin_resize` does nothing), touch as more
   than a pointer, GL. A real user's F11, Ctrl+T, Ctrl+W and (Firefox) Ctrl+Q go to the browser.
5. The development image (`build/gdk4-evidence/Dollyfile-gdk4-dev`, `dev.mjs`, `run-dev.sh`) is
   built over the earlier gtk-build; copy the recipe into `demos/gtk/` (and a line of its README)
   and repin it to use it again. The whole frame each present hands over is GTK 3's finding
   (`tasks/20261123-230512-gdk-dolly`, "Cost of a whole frame"), the same here.

## Done when

GTK 4's `dolly` backend is in gtk-build beside X11, chosen by `GDK_BACKEND` as GTK 3's is; a GTK 4
and libadwaita check program of the widgets and controllers Ladybird's front end uses runs from
one package straight on the page and on the X desktop, with a browser test of both in Chromium
and Firefox; the GTK 3 backend's probes measured both ways.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): GTK 4's dolly backend in gtk-build, chosen by `GDK_BACKEND`.
