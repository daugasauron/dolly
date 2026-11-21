# A riced X11 desktop image: IceWM, Ghostty, a GUI for amy

- STATUS: OPEN
- PRIORITY: 150
- TAGS: demo,x11,0.1.9

The owner (2026-11-21): a riced X11 image in a parallel workstream, Ghostty as the default
terminal, a GUI for amy, applications through amy, in line with the project's philosophy.
Brief: `work/briefs-2026-11-21/x11-rice.md`. Branch `feature/x11-rice`, demo `demos/desktop`.

## State (2026-11-21, 16:15)

Done, on `feature/x11-rice`: the image `desktop` (`demos/desktop`) boots in Chromium and Firefox
into IceWM with its taskbar, the wallpaper and one theme; Super+Enter opens Ghostty, Super+P
amy-gui, which lists the 210 packages, installs and removes one (`amy remove`, new) and opens
its applications; IceWM's menu lists what is installed from the desktop entries.
`demos/desktop/test/desktop-browser.mjs` proves it with xeyes in both browsers; the x11 and
ghostty-gtk tests pass on the changed server in both.

Left, in this order:

1. Merge `feature/gtk-apps` (Mousepad, galculator, GPicView, `gtk-runtime`): amy-gui installs
   `gtk-runtime` in place of its own schemas and `fonts.conf`; the test installs a GTK
   application; link its built images from `work/gtk-apps/dist` rather than rebuild GTK 3.
2. Fold `ghostty-desktop` into `ghostty-gtk` at a round that can rebuild it (a `bigbuild` slot),
   with `gtk-runtime` there too (the GTK apps agent's note).
3. A proportional font for GTK's windows (a package; Iosevka Term is all an image has).
4. The compositor by default once its cost is measured; a launcher that searches (dmenu or
   rofi) beside IceWM's menu; notifications need D-Bus (none in Dolly).
5. `docs/licences.md` has no rows for IceWM (LGPL-2.0-or-later, static: its source archive and
   recipe are served) and libXft: the document is pinned in `dolly-docs`; add them with the
   round. The core suite's `test/amy-browser.mjs` has no case for `amy remove` (the desktop
   test covers it): it could not be run in a narrowed catalog.
6. Escape in an IceWM menu and `icesh list` (Findings).

## Decisions

- **Window manager: IceWM 4.1.0.** One upstream program brings the window manager, the bar
  (taskbar with workspaces, window buttons, clock, toolbar buttons), the menus, a generator of
  menus from desktop entries (`icewm-menu-fdo`, plain C++, no GLib), the wallpaper (`icewmbg`)
  and a shell tool (`icesh`), all configured by text files read at run time. It needs only
  what `gtk-build` already holds (Xlib, the extension libraries, libpng, libjpeg-turbo, libXpm,
  fontconfig, FreeType) plus libXft, and starts programs at two places, so its `fork` is
  replaced by `posix_spawn` in a 70-line patch. Considered: dwm (configuration is compiled
  in; gaps need patches), i3, bspwm with sxhkd and polybar, spectrwm, awesome (xcb extension
  libraries `x11-libs` does not build, several programs each with `fork`, or Lua with
  GObject introspection): each a larger port for one screenshot's difference. A tiling WM
  stays possible as a further package; the session's configuration is the only thing tied
  to IceWM.
- **Its release tarball is lzip**, which no package reads: the source is the archive GitHub
  makes of the release tag (no generated configure script, which the Makefile in the recipe
  does not need).
- **Built by a Makefile in the recipe**, not upstream's CMake: its `po`, `doc` and `man`
  directories want gettext, asciidoctor and perl.
- **Text is Xft's.** The server has two fonts of its own; `libxft` is a package of its own
  because GTK's stack does not build it (pango's Xft backend is off).
- **One font and one palette**: Iosevka Term (the `display` package's, already in every
  image) and Tokyo Night's colours, in IceWM's theme (flat, no pixmaps: a text file),
  GTK's `gtk.css` (libadwaita's named colours for Ghostty, rules for GTK's own theme) and
  Ghostty's configuration.
- **The wallpaper is drawn**, by a cairo program as its package is built: no image to
  licence or download, and its colours are the palette's.
- **Every window has IceWM's frame**: Ghostty with `window-decoration = server`, amy-gui
  without a header bar. One renderer draws the title bars, the borders (the accent around the
  active window) and the close button, from one theme; GTK's client-side frames looked
  different in each toolkit (libadwaita's, and GTK's own white `solid-csd` border).
- **amy-gui is plain GTK 4 in C**, no libadwaita and no GApplication (no session bus in
  Dolly): a window, a list, a search field. It runs `amy` with `posix_spawn` and reads its
  output from a pipe in GLib's main loop; it finds a package's applications among the files
  `/etc/dolly/files/NAME` records. It builds in under a minute.
- **The image is `desktop`**; `x11-desktop` stays the plain session.
- **Applications**: `xeyes` and `xclock` carry desktop entries now, so there is something to
  install whose application the menu then shows.

## Findings

- **The server's visual had red in the low byte** (the SDL window surface's masks, the page's
  RGBA). IceWM's PNG, JPEG and scaling code writes `A<<24|R<<16|G<<8|B` whatever the visual's
  masks, so the wallpaper and its icons came out with red and blue exchanged (measured: the
  first boot's wallpaper was brown, GTK's and IceWM's own colours right). Fixed in the server,
  not in IceWM: Xsdl's screen is now a surface of its own with the masks every other X server
  has (`0xff0000` red), and damage is blitted to the window's surface, SDL converting. Cost: one
  conversion of the damaged rectangles a frame, and `x11-window` (Godot, PhotoCraft in X) now
  swaps bytes it copied before.
- **`icesh list` hangs** (20 s until Ctrl+C, Chromium): not investigated; `icesh` is in the
  package and unused by the session.
- **Escape and Enter do not close or activate an IceWM menu** from the page's keyboard in the
  test (Playwright), while letters (the items' hotkeys) and arrows do. Not investigated: the
  test drives the menu by hotkeys.
- **No `fork`**: IceWM (2 places), `icewmbg --fork`, `icewm-session` (not built). **No
  `wordexp`, `daemon`, `getprogname`** in libc: the patch splits words itself, as IceWM asks
  for no expansion (`WRDE_NOCMD`).
- `icewm-menu-fdo` writes the menu in 24 ms; IceWM runs it at each opening of Applications.
- Build times (Chromium, `slot.sh build`): icewm 56 s to package (compile about 3 min),
  amy-gui 53 s, libxft and the wallpaper under a minute, xorg-server 170 s, the `desktop`
  image 12 s. The image is 122 MB.
- **ghostty-gtk does not rebuild in a `build` slot** (6 GB): Chrome's tab crashed after about
  15 minutes of `zig build` with the build's peak at 6014 MiB (integrate-018 built it at a peak
  of 5932 MiB). So its desktop entry and icons, which are four rows of its recipe, are the
  package `ghostty-desktop` for now, built from the same source archive without compiling
  anything. To fold into `ghostty-gtk` at the round that next rebuilds it (a `bigbuild` slot).
- **A compositor runs**: xcompmgr 1.1.10 (X.Org's, unchanged, a package of `demos/x11`) draws
  the session through Composite, Damage and Render on Xsdl (Chromium, 2026-11-21): windows and
  text stay right. It is installed and not started: its shadows hardly show on the dark
  wallpaper, and its cost a frame is not measured yet.
- **GTK without GApplication has no program name**, so no `WM_CLASS`: amy-gui sets it
  (`g_set_prgname`), and IceWM's `winoptions` then place it and its taskbar button has its icon.
- `amy remove`: see the commit; a package of the image's own recipe is refused, and nothing
  records which packages need another.
