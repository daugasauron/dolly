# Qt

Qt 6's qtbase, built inside Dolly from upstream's release by its own CMake, as static
libraries for Qt programs the [`gtk-build`](../gtk/README.md) toolchain builds: Ladybird's Qt
front end among them. A Qt program is a window on Dolly's X server ([`x11`](../x11/README.md))
or straight on the page, from one build.

## Images

- `qtbase`: Qt 6's Core, Gui and Widgets modules with moc, rcc and uic and two platforms, X11's xcb and Dolly's page, static libraries and CMake packages for Qt programs the `gtk-build` toolchain builds.
- `xcb-util`: the X client libraries Qt's xcb platform links beyond `x11-libs`: libxcb's extension libraries and the xcb-util libraries.
- `libxkbcommon`: libxkbcommon and libxkbcommon-x11, the keymaps Qt's xcb platform reads from the X server.
- `qt-check`: a Qt Widgets window of the parts a browser's front end uses, which writes each thing it is told; the page or an X window, chosen as it starts.

## Use

A Qt program is built by CMake as upstream documents it, `find_package(Qt6 COMPONENTS
Widgets)` and `qt_add_executable`, which links both platform plugins into it. Its link
names what static libraries need and CMake's find modules do not: `-pthread` (CMake finds
pthread's names in the unthreaded libc) and `-lbrotlidec -lbrotlicommon` (FreeType reads
WOFF2 with Brotli), as `Dollyfile-qt-check` does. It chooses as it starts:
`QT_QPA_PLATFORM=dolly` or `QT_QPA_PLATFORM=xcb`, and without the variable the X server
`DISPLAY` names, else the page (Qt's own order of `QT_QPA_PLATFORMS="dolly;xcb"`).

## Key files

- [`Dollyfile-qtbase`](Dollyfile-qtbase), [`qtbase-dolly.patch`](qtbase-dolly.patch): Qt
  has no generic Unix and stops with an `#error` on a system it does not list; the patch
  names Dolly there (`Q_OS_DOLLY`, then `Q_OS_UNIX` as on every Unix), adds wasm64 beside
  wasm32 to double-conversion's list of systems whose floating point is IEEE's, and adds the
  dolly plugin to Qt's platforms. [`mkspecs/dolly-clang`](mkspecs/dolly-clang) is the mkspec:
  Qt's POSIX one with Clang's flags. Left out: the modules Ladybird does not use, OpenGL,
  QProcess (Dolly has no `fork`), dynamic plugins, shared memory and Xlib.
- [`qpa-dolly/`](qpa-dolly): Qt's `dolly` platform. Its windows are images; the plugin is
  their window manager, as GDK 4's dolly backend is GTK's: a main window fills the page, a
  dialog floats under a title that moves and closes it, menus and tooltips are above. It
  composes the page's frame of them, redrawing what changed, and presents it with
  `display@0`; `input@0`'s records become Qt's events for the window an X server would send
  them to (the one under the pointer, the one a button was pressed in, a popup's grab, the
  window with the keys), and the clipboard is the page's (`clipboard@0`). While the program
  has the page its terminal makes no signal of the interrupt key, so Ctrl+C is Copy. The
  caret does not blink: each blink would be a whole frame handed to the page.
- [`Dollyfile-xcb-util`](Dollyfile-xcb-util), [`Dollyfile-libxkbcommon`](Dollyfile-libxkbcommon):
  what Qt's xcb platform needs that `x11-libs` has not. libxkbcommon is 1.9.2, its last
  release Berkeley Yacc builds (1.10 asks for GNU Bison).
- Fonts: Qt finds them with fontconfig, whose configuration is `gtk-runtime`'s.

Test: `npm run test:demos -- qt` ([`test/`](test/)).
