# GTK

GTK 4 and the libraries it is built on, on the way to Ghostty's GTK window on
Dolly's X server ([`x11`](../x11/README.md)). Each is built inside Dolly from a pinned
upstream release.

## Images

- `pcre2`: PCRE2's 8-bit library, GLib's regular expressions.
- `glib`: GLib, GObject and GIO, with their tools.
- `libepoxy`: libepoxy, OpenGL function dispatch with EGL and GLX, a static library.
- `gtk-build`: A build stage: GTK 4 with its X11 and page backends and its libraries.
- `gtk3`: GTK 3 with its X11 and page backends, and ATK, as static libraries.
- `gtksourceview4`: GtkSourceView 4, the source code widget of GTK 3 editors.
- `gtk-runtime`: what a GTK program reads as it starts: schemas, fontconfig, icons, types.
- `adwaita-icon-theme-legacy`: GNOME's legacy Adwaita icons: the icon theme of GTK 3 programs.
- `desktop-file-utils`: `update-desktop-database` and the other desktop entry tools.
- `gtk4-check`: a GTK 4 window of the widgets a browser's front end uses: a backend check.
- `libhandy`: libhandy, GNOME's adaptive widgets for GTK 3, a static library.
- `librsvg2.40`: librsvg 2.40, the last in C: gdk-pixbuf's SVG loader for GTK 3.
- `urw-base35-fonts`: URW's base 35 fonts: what Poppler draws a PDF's unembedded text in.
- `shared-mime-info`: freedesktop.org's database of file types, with `update-mime-database`.

## Use

A GObject program is linked as usual; GObject's `pkg-config` file adds
`--dolly-cast-emulation`, with which `cc` passes the program through Binaryen's
cast emulation (the `binaryen` package of [`tools`](../tools/README.md)):

    cc -pthread prog.c -o prog $(pkg-config --cflags --libs gio-2.0)

GObject calls functions through pointers cast to types of other parameters
(a `G_DEFINE_TYPE` class's init functions, a handler of fewer parameters than
its signal passes, `g_list_sort`), which traps in WebAssembly. The pass makes
every indirect call go through one signature, and `dso@0`'s FFI calls such a
program in it. A GLib program is threaded (`threads@0`) and records `dso@0`
for libffi.

## Key files

- [`Dollyfile-glib`](Dollyfile-glib), [`glib-dolly.patch`](glib-dolly.patch):
  upstream's Meson build; the patch makes `g_unix_fd_query_path` say it is not
  supported here, as on Hurd, where upstream stops with an `#error`.
- [`Dollyfile-pcre2`](Dollyfile-pcre2): PCRE2 from its generic configuration.
- [`Dollyfile-gtk-build`](Dollyfile-gtk-build): each library by its own Meson
  build, over the packages of FreeType, expat, libjpeg-turbo, libtiff, gperf
  (fontconfig's build runs it), pixman, libepoxy, Mesa and X's client libraries.
  Two patches: [`fontconfig-dolly.patch`](fontconfig-dolly.patch) names Dolly
  in `fcstat.c`'s list of systems whose `statfs` it reads, where upstream stops
  with an `#error`; [`gtk-dolly.patch`](gtk-dolly.patch) builds GTK's library
  as the build's default library asks, static here, where upstream always
  builds it shared (every package exports static libraries), and has GTK's
  build take the `dolly` backend as it takes its own: an option, a line of
  `gdkconfig.h` and the name in GDK's list. CSS `round()` computes each mode
  with its own function (`ceil`, `floor`, `trunc`) rather than by setting the
  rounding direction, which WebAssembly does not have.
- gdk-pixbuf loads a picture's format from a module, and a static program
  loads none: PNG, JPEG and XPM are built in, and
  [`gdk-pixbuf-dolly.patch`](gdk-pixbuf-dolly.patch) takes an SVG loader
  where the program links one. That loader is
  [`librsvg2.40`](Dollyfile-librsvg2.40), the last librsvg written in C (2.40.21,
  with libcroco): today's librsvg is Rust, and gdk-pixbuf's own newer loader,
  glycin, runs each format in a sandboxed process. GTK 3 draws its check and
  radio marks and every symbolic icon from SVG, recoloured through XInclude
  and CSS, which a smaller SVG reader does not do. The `gtk3` package's
  pkg-config file names the loader, so a GTK 3 program holds it; a GTK 4
  program (Ghostty) has to name it itself
  (`-Wl,--undefined=_gdk_pixbuf__svg_fill_vtable -lrsvg-2 -lcroco-0.6 -lxml2`).
- [`Dollyfile-libepoxy`](Dollyfile-libepoxy): libepoxy by its Meson build, as GTK built it.
- [`Dollyfile-gtk3`](Dollyfile-gtk3): ATK, the stub library alone of
  at-spi2-core, and GTK 3 by their Meson builds, with the input methods built
  in. [`gtk3-dolly.patch`](gtk3-dolly.patch) leaves out the accessibility
  bridge, which GTK's X11 backend always links and which speaks D-Bus: Dolly
  has no bus, and the query of GIO modules after the install, whose tool the
  `glib` package has not. It also has GTK's build take the `dolly` backend as
  it takes its own: an option, a line of `gdkconfig.h` and the name in GDK's list.
  [`Dollyfile-gtksourceview4`](Dollyfile-gtksourceview4) builds
  its library as the default library, static, where upstream builds it shared.
- [`gdk-dolly/`](gdk-dolly): GDK 3's `dolly` backend, with which a GTK 3
  program is on the page without an X server. Its toplevels are cairo
  surfaces; the backend is their window manager (the main window fills the
  page, a dialog floats under a title that moves and closes it, menus and
  tooltips are above), makes the page's frame of them, redrawing what changed,
  and presents it with `display@0` only when a pixel did (a caret drawn where it
  was is no frame); `input@0`'s records become GDK's events,
  with the grabs, crossings and focus an X server would decide, and the
  CLIPBOARD selection is the page's clipboard (`clipboard@0`). While the
  program has the page its terminal makes no signal of the interrupt key
  (`ISIG` off), so Ctrl+C is Copy, as in a window on a desktop, and the
  program's Quit ends it. A program
  built with the `gtk3` package holds both backends and chooses when it
  starts: `GDK_BACKEND=dolly` or `GDK_BACKEND=x11`, and without the variable
  the X server `DISPLAY` names, else the page. It therefore names `display@0`,
  `input@0` and `clipboard@0` on X too. Not there: drags between windows, a
  cursor of a program's own picture, touch as more than a pointer, OpenGL.
- [`gdk4-dolly/`](gdk4-dolly): GDK 4's `dolly` backend, the same on GDK 4's
  surfaces: toplevels and popups (menus, popovers, tooltips), each a cairo
  buffer GSK's cairo renderer paints into, composed on the page's frame where
  they changed and presented with `display@0` only when a pixel did; the
  keys go to the toplevel that has them (GTK hands them to its popovers),
  a popup's grab takes the presses outside the program's surfaces, and the
  clipboard is the page's. A window GTK decorates itself (a header bar) gets
  no title of the backend's; GTK's own moves a floating one. A program built
  over `gtk-build` holds both backends and chooses as GTK 3's do, so it names
  `display@0`, `input@0` and `clipboard@0` on X too.
  [`gtk4-check/`](gtk4-check) is its check program: Ladybird's widgets
  and controllers (`test/gtk4-standalone-browser.mjs`).
- [`Dollyfile-gtk-runtime`](Dollyfile-gtk-runtime): the files a static link
  leaves out, once for every GTK program
  ([applications](../gtk-apps/README.md)). GLib reads one compiled file of
  schemas per data directory, so it holds GTK's alone; a program with its own
  compiles them into a directory of its own.
- fontconfig's configuration (`gtk-runtime`) reads `/etc/fonts/conf.d`, where
  [`urw-base35-fonts`](Dollyfile-urw-base35-fonts) names its fonts for the
  PostScript families they stand in for, and ends every family list with the
  terminal's font: a family the image has no font for (GTK's `Sans`) stays
  that font when a package adds fonts.
- [`Dollyfile-adwaita-icon-theme-legacy`](Dollyfile-adwaita-icon-theme-legacy):
  GTK 3's own theme, Adwaita, is SVG pictures, whose gdk-pixbuf loader is
  librsvg, a Rust library; the legacy theme has the same names as PNG. A
  desktop names it in its GTK settings (`gtk-icon-theme-name = AdwaitaLegacy`
  in `/etc/gtk-3.0/settings.ini`), where it sets GTK's style: the packages
  carry no setting or style of their own.
- [`Dollyfile-shared-mime-info`](Dollyfile-shared-mime-info):
  `update-mime-database` by one `c++` command, run on upstream's description
  of the types as written: its Meson merges translations into it with GNU
  gettext's `msgfmt`, which Dolly has not.
