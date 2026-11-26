# GTK

GTK 4 and the libraries it is built on, on the way to Ghostty's GTK window on
Dolly's X server ([`x11`](../x11/README.md)). Each is built inside Dolly from a pinned
upstream release.

## Images

- `pcre2`: PCRE2's 8-bit library, GLib's regular expressions.
- `glib`: GLib, GObject and GIO, with their tools.
- `libepoxy`: libepoxy, the OpenGL function pointer dispatch, with EGL and GLX, a library for programs the `cc` package builds, by upstream's Meson; it brings the `x11-libs` and `mesa` packages its pkg-config file requires, and no compiler.
- `gtk-build`: A build stage: GTK 4 with two GDK backends, X11 and Dolly's page, and the libraries under it (FreeType, FriBidi, HarfBuzz, fontconfig, cairo, pango, gdk-pixbuf with its PNG, JPEG and XPM loaders, graphene, libepoxy and the rest), as static libraries.
- `gtk3`: GTK 3 with two GDK backends, X11 and Dolly's page, and ATK: static libraries beside GTK 4 over the same libraries, for GTK 3 programs the `gtk-build` toolchain builds.
- `gtksourceview4`: GtkSourceView 4, the source code widget of GTK 3 editors, a static library with its language definitions and style schemes.
- `gtk-runtime`: what a GTK program reads as it starts: the settings schemas of GTK 3 and 4, compiled, fontconfig's configuration and the index of the hicolor icon theme; it brings `adwaita-icon-theme-legacy` and `shared-mime-info`, and a package of a GTK program installs it.
- `adwaita-icon-theme-legacy`: GNOME's legacy Adwaita icons, PNG pictures of actions, places, file types and devices: the icon theme of GTK 3 programs.
- `desktop-file-utils`: `update-desktop-database`, which writes the cache from which GIO learns the programs that open a type of file, with `desktop-file-validate` and `desktop-file-install`; a desktop runs it after it installs a program.
- `gtk4-check`: a GTK 4 and libadwaita window of the widgets and controllers a browser's front end uses, which writes each thing it is told: the check of GTK 4's two backends.
- `libhandy`: libhandy, GNOME's adaptive widgets for GTK 3, a static library for GTK 3 programs the `gtk-build` toolchain builds.
- `librsvg2.40`: librsvg 2.40, the last written in C, with libcroco: gdk-pixbuf's SVG loader, which a GTK 3 program links through the `gtk3` package.
- `urw-base35-fonts`: URW's base 35 fonts, of the widths of Helvetica, Times, Courier, Symbol and Zapf Dingbats, with fontconfig's names for them: what Poppler draws a PDF document's unembedded text in.
- `shared-mime-info`: freedesktop.org's database of file types, compiled, with `update-mime-database`: how GIO names a file's type.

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
  `gdkconfig.h` and the name in GDK's list.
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
  Until the seed's libc takes `AT_NO_AUTOMOUNT`
  ([task](../../tasks/20261121-055631-statx-automount/TASK.md)) the package
  wraps `statx` for the programs that link it, and until its `sigaction`
  takes `SA_NOCLDSTOP` ([task](../../tasks/20261121-221312-sigaction-nocldstop/TASK.md))
  that call too, so that GLib learns of a child's end. [`Dollyfile-gtksourceview4`](Dollyfile-gtksourceview4) builds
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
