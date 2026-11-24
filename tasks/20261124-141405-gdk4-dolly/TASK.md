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

## State (2026-11-24 23:30)

**A GTK 4 and libadwaita window is drawn straight on the page in Chromium and Firefox**, by
GDK 4's dolly backend (`demos/gtk/gdk4-dolly/`, five C files and a header, about 2,900 lines)
compiled in a development session over gtk-build, not yet in a package: `gtk4-check`
(`demos/gtk/gtk4-check/`) fills the page; its view takes a click, keys and the wheel; the
header bar's tooltip, the menu (a popover) with hover and Down, the alert dialog, the location
entry's toast, a new tab, the file and colour dialogs (floating toplevels with this backend's
title, moved by it and closed by its box) show and go; Ctrl+A Ctrl+C in the entry puts its text
in the browser's clipboard and Ctrl+V pastes the browser's; a smaller page lays the window out
again (`build/gdk4-evidence/shot-*`, `dev-r5.log`, `dev-f1.log`).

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

## Done when

GTK 4's `dolly` backend is in gtk-build beside X11, chosen by `GDK_BACKEND` as GTK 3's is; a GTK 4
and libadwaita check program of the widgets and controllers Ladybird's front end uses runs from
one package straight on the page and on the X desktop, with a browser test of both in Chromium
and Firefox; the GTK 3 backend's probes measured both ways.
