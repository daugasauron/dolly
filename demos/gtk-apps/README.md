# GTK applications

Desktop applications in GTK windows on Dolly's X server
([`x11`](../x11/README.md)), each built inside Dolly from its upstream release
over the GTK 3 of [the GTK demo](../gtk/README.md), and installed by amy with
its desktop entry and icon.

## Images

- `mousepad`: Mousepad, Xfce's text editor, with tabs, search and syntax highlighting, a package; it needs an X server.
- `galculator`: galculator, a calculator with algebraic, RPN and formula entry, a package; it needs an X server.
- `gpicview`: GPicView, LXDE's image viewer for PNG and JPEG pictures, a package; it needs an X server.

Open `/x11-desktop/` and, in its xterm, `amy install mousepad galculator gpicview`,
then `mousepad FILE &`, `galculator &` or `gpicview PICTURE &`: twm places
the window where the pointer clicks.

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
- Each package holds `/usr/share/applications/NAME.desktop` and its icon
  under `/usr/share/icons/hicolor/`, and installs `gtk-runtime`. A program
  with settings schemas of its own (Mousepad) keeps them compiled in a data
  directory of its own, which it adds to the ones GLib reads: one package
  cannot add to another's `gschemas.compiled`.

## Limits

- Text is drawn in the terminal's font, the one an image has in
  `/usr/share/fonts`. Icons are the ones GTK 3 carries (its stock icons); no
  icon theme is installed, so another themed icon is GTK's missing-image mark.
- Ctrl+V is not a key here: the page takes it, and Shift+Insert, as the user's
  paste, and types the browser's clipboard into the window under the pointer;
  the X server holds no `clipboard@0`, so X's CLIPBOARD selection and the
  page's clipboard do not meet. Between X programs the selections work: a
  selection made with the pointer is pasted by the middle button, and a
  program that asks for CLIPBOARD gets what galculator or Mousepad copied.
- Mousepad warns that it runs as root, which every Dolly program does.
  galculator keeps its settings only where `~/.config` exists.
- GPicView shows PNG and JPEG pictures, the loaders `gtk-build`'s gdk-pixbuf has.
- No translations (the builds have no gettext), no printing (GTK loads its
  print backends as modules, which a static program has not), no spell
  checking, and no D-Bus: a second `mousepad` is a second process.
- GLib has no file monitor of the kernel's here: Mousepad learns of another
  program's change to an open file within five seconds, and its settings
  schema's override keeps it from taking its own save for one.

Test: `npm run test:demos -- gtk-apps` ([`test/`](test/)).
