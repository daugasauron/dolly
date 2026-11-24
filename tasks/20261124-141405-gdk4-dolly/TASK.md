# GTK 4 straight on the page: a dolly GDK backend for GTK 4, for Ladybird's window

- STATUS: OPEN
- PRIORITY: 130
- TAGS: gtk,display,0.1.9

The owner (2026-11-23): "dolly apps in general, ideally they can run both 'standalone' and also
through X, using the same 'base'." 2026-11-24 22:45: "Ladybird is now the highest focus!"
Ladybird's front end is its GTK 4 one (`UI/Gtk`: GTK 4 and libadwaita); through GTK 4's X11
backend it is a window on the X desktop, and straight on the page it needs GDK 4's own `dolly`
backend, the GTK 3 one's sibling (`tasks/20261123-230512-gdk-dolly`, `demos/gtk/gdk-dolly/`).

Branch `feature/gdk4-dolly` (tree `work/gdk4`), from `feature/gdk-dolly` `715443db4`.

## State (2026-11-25 00:35)

**One gtk4-check package runs straight on the page and as a window on the X desktop, in Chromium
and Firefox** (`demos/gtk/test/gtk4-standalone-browser.mjs`, 2026-11-25 00:33, all four passed:
alone 19.0 s and 20.3 s, on X 7.5 s and 9.1 s). gtk-build builds GTK 4 with GDK's X11 and dolly
backends (`gtk-dolly.patch`); `gtk4-check` (`demos/gtk/gtk4-check/`) is a GTK 4 and libadwaita
window of the widgets and controllers Ladybird's front end uses. Alone (`GDK_BACKEND=dolly`, the
default image, no X server): its window fills the page; its view marks a click, two keys and a
wheel notch; its menu opens over the view and a press outside closes it, leaving the pixels as
they were, as the alert dialog's Cancel does; the location entry takes keys and Enter, Ctrl+A
Ctrl+C puts its text in the browser's clipboard and Ctrl+V pastes the browser's; the menu makes
the window fullscreen and back and quits, and the shell reads the program's lines in order. On X
(`GDK_BACKEND=x11`, x11-desktop, twm): the same view marks a click and a key, and the program
writes that its display is `GdkX11Display`.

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

## Findings

- **Every program linked over this gtk-build names `display@0`, `input@0` and `clipboard@0`**
  (GDK's list of backends refers to the dolly one, whose clients carry their records). Ghostty's
  recipe (`demos/ghostty-gtk/Dollyfile-ghostty-gtk`) declares none of them and is not changed
  here (its owner's); built over this gtk-build its sealing would ask for those three lines.
  Ladybird's GTK front end needs the same three.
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

## Done when

GTK 4's `dolly` backend is in gtk-build beside X11, chosen by `GDK_BACKEND` as GTK 3's is; a GTK 4
and libadwaita check program of the widgets and controllers Ladybird's front end uses runs from
one package straight on the page and on the X desktop, with a browser test of both in Chromium
and Firefox; the GTK 3 backend's probes measured both ways.
