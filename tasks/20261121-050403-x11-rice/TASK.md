# A riced X11 desktop image: IceWM, Ghostty, a GUI for amy

- STATUS: OPEN
- PRIORITY: 150
- TAGS: demo,x11,0.1.9

The owner (2026-11-21): a riced X11 image in a parallel workstream, Ghostty as the default
terminal, a GUI for amy, applications through amy, in line with the project's philosophy.
Brief: `work/briefs-2026-11-21/x11-rice.md`. Branch `feature/x11-rice`, demo `demos/desktop`.

## State (2026-11-21)

In progress: see the sections below; this section is rewritten at each checkpoint.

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
- **amy-gui is plain GTK 4 in C**, no libadwaita and no GApplication (no session bus in
  Dolly): a window, a list, a search field. It runs `amy` with `posix_spawn` and reads its
  output from a pipe in GLib's main loop; it finds a package's applications among the files
  `/etc/dolly/files/NAME` records. It builds in under a minute.
- **The image is `desktop`**; `x11-desktop` stays the plain session.
- **Applications**: `xeyes` and `xclock` carry desktop entries now, so there is something to
  install whose application the menu then shows.
