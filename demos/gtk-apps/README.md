# GTK applications

Desktop applications in GTK windows on Dolly's X server
([`x11`](../x11/README.md)), each built inside Dolly from its upstream release
over the GTK 3 of [the GTK demo](../gtk/README.md), and installed by amy with
its desktop entry and icon. Mousepad is also on the page alone, without an X
server: in the default image, `amy install mousepad` and `mousepad FILE`
(GDK's `dolly` backend; `GDK_BACKEND=x11` or `dolly` chooses where both could be).

## Images

- `mousepad`: Mousepad, Xfce's text editor, with tabs, search and syntax highlighting, a package: a window on an X server, or alone on the page.
- `galculator`: galculator, a calculator with algebraic, RPN and formula entry, a package; it needs an X server.
- `gpicview`: GPicView, LXDE's image viewer for PNG, JPEG, XPM and SVG pictures, a package; it needs an X server.
- `emacs-gtk`: GNU Emacs 31.1 in a GTK 3 window, with menus, a tool bar and the mouse, a package over the `emacs` package's Lisp; it needs an X server.
- `evince`: Evince, GNOME's document viewer, for PDF documents, a package; it needs an X server.
- `poppler`: Poppler, the PDF library, with its tools: `pdftoppm`, `pdftocairo`, `pdftotext`, `pdfinfo` and the rest.
- `geany`: Geany, a programmer's editor with a symbol list and build commands that run Dolly's compilers, a package; it needs an X server.
- `netsurf`: NetSurf, a web browser (HTML, CSS and images, no JavaScript) in a GTK 3 window, fetching through the HTTP broker, a package; it needs an X server.
- `mtpaint`: mtPaint, a painting program for pixel art and photographs, with layers, palettes and effects, a package; it needs an X server.
- `pcmanfm`: PCManFM, LXDE's file manager, with tabs, a places pane and file operations, a package; it needs an X server.

Open `/x11-desktop/` and, in its xterm, `amy install mousepad galculator gpicview pcmanfm emacs-gtk evince`,
then `mousepad FILE &`, `galculator &`, `gpicview PICTURE &` or
`pcmanfm DIRECTORY &`, `emacs-gtk FILE &` or `evince FILE.pdf &`: twm
places the window where the pointer clicks. A
double click in PCManFM opens a text file in Mousepad and a picture in
GPicView.

## Key files

- [`Dollyfile-mousepad`](Dollyfile-mousepad): Mousepad by its own Meson over
  the `gtk3` and `gtksourceview4` packages, its settings kept in a file
  (upstream's `keyfile-settings`). [`mousepad-dolly.patch`](mousepad-dolly.patch)
  installs the desktop entry as upstream wrote it (the build merges
  translations into it with GNU gettext's `msgfmt`, which Dolly has not) and
  has the program export `mousepad_get_resource`, so that wasm-ld keeps the
  object whose constructor registers its menus.
- [`Dollyfile-galculator`](Dollyfile-galculator): galculator, unchanged, by a
  `config.h` that states what its configure script would find and one `cc`
  command. It is linked with `-rdynamic`, as upstream links it: GtkBuilder
  finds the functions its interface files name in the program.
- [`Dollyfile-gpicview`](Dollyfile-gpicview): GPicView, unchanged, the same way.
- [`Dollyfile-pcmanfm`](Dollyfile-pcmanfm): PCManFM, libfm and menu-cache's
  client library by one Makefile, linked into one program, without libfm's
  modules (libraries it would load) and its Vala custom actions. Three patches
  of a line each, for what Dolly has not:
  [`libfm-dolly.patch`](libfm-dolly.patch) starts a file's program in the form
  GLib runs by `posix_spawn` (no function between fork and exec);
  [`menu-cache-dolly.patch`](menu-cache-dolly.patch) has the library report
  that its daemon, which it would fork, is not there, where it ended the
  program; [`pcmanfm-dolly.patch`](pcmanfm-dolly.patch) goes on where
  `SO_REUSEADDR` cannot be set on its local socket. The package's
  `/usr/share/applications/mimeapps.list` names this demo's program for a
  directory, a text file and a picture: GIO learns which programs name a type
  from `update-desktop-database`'s cache, which nothing writes when amy
  installs a package.
- Each program is linked with `-rdynamic`, as GModule's pkg-config file
  expects of a program that looks symbols up in itself: GTK does at start, and
  GtkBuilder for a type or handler it is given by name. Without it GLib
  printed two or three criticals a program.
- Each package holds `/usr/share/applications/NAME.desktop` and its icon
  under `/usr/share/icons/hicolor/`, and installs `gtk-runtime`. A program
  with settings schemas of its own (Mousepad) keeps them compiled in a data
  directory of its own, which it adds to the ones GLib reads: one package
  cannot add to another's `gschemas.compiled`.

- [`Dollyfile-emacs-gtk`](Dollyfile-emacs-gtk): Emacs for GTK 3 with cairo and
  HarfBuzz, the program and its dump alone: it installs the
  [`emacs`](../emacs/README.md) package and builds on that package's
  bytecode, so its build compiles C and dumps.
  [`prepare-emacs-gtk.sh`](prepare-emacs-gtk.sh) runs the release's
  `configure` in the pinned Emscripten container, as the emacs demo's does
  ([bootstrap exceptions](../../docs/sources.md#bootstrap-exceptions)); every
  object is compiled in Dolly. The container has no GTK or X:
  [`emacs-gtk-pkg-config`](emacs-gtk-pkg-config) states what pkg-config
  prints in `gtk-build` with `gtk3`, the named libraries are empty archives
  there, and the script states the few results that need the real ones.
- [`Dollyfile-poppler`](Dollyfile-poppler): Poppler by its CMake, with two
  one-line changes made by `sed`: `-pthread` where its CMake gives clang
  `-fno-check-new` (Dolly's `c++` does not take the flag, and the CMake drops
  the caller's flags), and `Object`'s constructor takes an array's
  `unique_ptr` by reference, as libc++ needs where `Array` is only declared.
- [`Dollyfile-evince`](Dollyfile-evince), [`evince-dolly.patch`](evince-dolly.patch):
  Evince loads each kind of document from a module. The patch links the PDF
  backend into the program, which looks the backend's entry up in itself
  (`g_module_open (NULL)`, with `-rdynamic`), builds Evince's two libraries
  static, installs the desktop entry and the backend's description without
  `msgfmt`, and finds zlib by pkg-config. Its schema is compiled in a data
  directory of its own; `/usr/bin/evince` is a launcher that names the
  directory (`GSETTINGS_SCHEMA_DIR`) and runs upstream's program, since
  Evince, unlike Mousepad, does not add it itself.
- Mousepad's and PCManFM's patches also take out their warning of the root
  account: every Dolly program runs as user 0, and neither has a setting.

## Limits

- Text is drawn in the terminal's font, the one an image has in
  `/usr/share/fonts`. The packages carry no GTK setting or style: the look
  is the desktop's. Icons are the ones GTK 3 carries (its stock icons) until
  the desktop's settings name the legacy Adwaita theme `gtk-runtime`
  installs; another themed icon is GTK's missing-image mark till then.
- PCManFM has no search, application menu ("Open with" takes a command),
  custom actions or volumes. "Open in Terminal" and thumbnailer programs
  do not start: libfm starts those by fork.
- Ctrl+V is not a key here: the page takes it, and Shift+Insert, as the user's
  paste, and types the browser's clipboard into the window under the pointer;
  the X server holds no `clipboard@0`, so X's CLIPBOARD selection and the
  page's clipboard do not meet. Between X programs the selections work: a
  selection made with the pointer is pasted by the middle button, and a
  program that asks for CLIPBOARD gets what galculator or Mousepad copied.
- galculator keeps its settings only where `~/.config` exists.
- GPicView shows PNG, JPEG, XPM and SVG pictures, the loaders these programs have.
- Evince reads PDF alone and opens one window a process. Text in Helvetica,
  Times, Courier, Symbol or Zapf Dingbats that a document does not embed is
  drawn in URW's fonts of those widths (`urw-base35-fonts`, which `evince`
  and `poppler` install); text in another font it does not embed is drawn in
  the terminal's font.
- NetSurf is the Wine demo's NetSurf with the GTK front end of the same
  release ([its notes](../wine/README.md#netsurf) say what fetching through
  the browser means: simple requests, CORS, redirects, no cookies, `site:/`).
  [`prepare-netsurf-gtk.sh`](prepare-netsurf-gtk.sh) takes that demo's
  prepared tree, patch and `curl-dolly.h` and adds the front end; nothing of
  the release is pinned or patched twice. It draws no SVG (the `librsvg2.40`
  package has the library for gdk-pixbuf, not its headers) and runs no
  JavaScript. Besides a page it asks for the site's `favicon.ico`. NetSurf
  fetches its search provider's icon as it starts and has no option against
  that: the package installs the release's provider list
  (`/usr/share/netsurf/SearchEngines`) with NetSurf's own picture as every
  icon, so a provider is asked nothing until the user searches.
- Geany has no plugins, no terminal tab and no single instance (a second
  `geany` is a second process). Its build commands run through `/bin/sh`
  with Geany's descriptors open, and those for C and C++ name `cc` and `c++`
  (`amy install cc`); Execute starts `xterm`. GLib warns once that user 0
  has no entry (`getpwuid_r`): Dolly has no user database.
- mtPaint's file window takes a name within the directory it shows; its
  "File Actions", which start other programs by fork, do nothing here, and it
  has no JPEG 2000, WebP or colour management (libraries the image lacks).
- No translations (the builds have no gettext), no printing (GTK loads its
  print backends as modules, which a static program has not), no spell
  checking, and no D-Bus: a second `mousepad` is a second process.
- GLib has no file monitor of the kernel's here: Mousepad learns of another
  program's change to an open file within five seconds, and its settings
  schema's override keeps it from taking its own save for one.

Test: `npm run test:demos -- gtk-apps` ([`test/`](test/)).
