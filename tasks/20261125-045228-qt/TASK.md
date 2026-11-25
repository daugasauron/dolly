# Qt 6 (qtbase) as packages: on X by xcb and straight on the page by a dolly platform plugin

- STATUS: OPEN
- PRIORITY: 60
- TAGS: ladybird,qt,0.1.9

The owner chose Qt for Ladybird's front end (`tasks/20261125-043324-ladybird-frontend`): upstream
deleted the GTK one, and Qt's has the bookmarks bar. Qt's qtbase is built inside Dolly from
upstream's release as static packages; one program draws on the X desktop through Qt's `xcb`
platform or straight on the page through a `dolly` platform plugin on `display@0`, `input@0`
and `clipboard@0` (`demos/qt/qpa-dolly/`), modelled on GTK 4's dolly GDK backend.

## State (2026-11-25)

qtbase configures and builds inside Dolly with both platforms, in a session
(`build/qt-evidence/bin/repl.mjs`, base gtk-build). One qt-check binary did the same in
Chromium and in Firefox:
- on the page (DISPLAY unset, dolly platform): its window fills the page; a click, keys, the
  wheel, the menu bar's menu (a press outside closes it, and Qt replays the press to the
  view), a dialog over the window (its Cancel, and the close box of the title the plugin
  draws), typing in the location entry with Enter, Ctrl+A, Ctrl+C to the browser's clipboard
  (the page's `clipboardCopy` is `copied`), Ctrl+V of text the browser's clipboard holds,
  fullscreen and back, and its Quit all reached it: it wrote `mapped dolly`, `press 1`,
  `key a`, `key b`, `scroll -120`, `dialog shown`, `dialog cancel`, `entry dolly`,
  `entry pasted`, `fullscreen 1`, `fullscreen 0`, `quit` (`bin/page-check.sh`). A click on the
  window a modal dialog blocks leaves the dialog above it; the dialog moves by its title.
- on Xsdl (DISPLAY=:0, xcb platform, twm placing it at a click): `mapped xcb`, `press 1`,
  `key a`, `scroll -120`, its menu, `quit`. Qt says the server has no RandR 1.2 and uses a
  screen of its own making. twm names the window "Untitled": Qt's xcb writes the title as
  `_NET_WM_NAME` alone, and `WM_NAME`, which twm reads, only through Xlib (`xcb_xlib`, left
  out). IceWM reads `_NET_WM_NAME`.

Not yet: the recipes built as images (written, sources staged and pinned, pass the source
suite) and the browser test (`demos/qt/test/qt-browser.mjs`, written from the session's
coordinates, not run: it needs the images). Waiting on the integrator: the two changes
outside demos/qt below (CMake with threads, byacc with backtracking); qtbase's image build
fails at AUTOMOC without the first.

For Ladybird's Qt front end: `find_package(Qt6 COMPONENTS Core Widgets)` from the qtbase
package in a build FROM gtk-build; its link adds `-pthread -lbrotlidec -lbrotlicommon`
(README's Use); its AUTOMOC needs the threaded CMake.

## Measured

- Configure 25 s, build 647 s (`ninja -j4`, the whole of qtbase's Core, Gui, Widgets, tools
  and both platform plugins), in a Chromium session.
- Installed: 110 MB (`libQt6Core.a` 14.7 MB, `libQt6Gui.a` 12.1 MB, `libQt6Widgets.a`
  13.1 MB, `libQt6XcbQpa.a` 1.0 MB, headers 8 MB), 29 MB gzipped.
- qt-check, a Qt Widgets program with both platforms linked in: 23.3 MB of wasm (Release,
  no wasm-opt).
- xcb-util's libraries 8 s, libxkbcommon (with its byacc) 25 s.

## What Ladybird needs

`UI/Qt/CMakeLists.txt` at the pin: `find_package(Qt6 REQUIRED COMPONENTS Core Widgets)`, and
`GuiPrivate` only on macOS; it links `Qt::Core Qt::Gui Qt::Widgets` and uses AUTOMOC, AUTORCC
and AUTOUIC. Its sources test `QT_VERSION` for 6.5, 6.6 and 6.7 at most. The newest qtbase
release is 6.12.1 (2026-11): qtbase alone, its Core, Gui and Widgets modules, with moc, rcc
and uic.

## Decisions

- qtbase 6.12.1, configured by its own CMake as a native build inside Dolly (no
  `CMAKE_SYSTEM_NAME`, so CMake does not cross-compile and Qt builds and runs its own moc, rcc
  and uic), static libraries.
- Qt has no generic Unix: `qsystemdetection.h` stops with `#error` for an OS it does not know.
  `qtbase-dolly.patch` names Dolly there (`__dolly__`, `Q_OS_DOLLY`, then `Q_OS_UNIX` as for
  every Unix) and adds the dolly plugin's directory to the platform plugins' list. The mkspec
  `dolly-clang` (`demos/qt/mkspecs/`) is Qt's POSIX one with Clang's flags.
- `QT_QPA_PLATFORMS="dolly;xcb"`: both plugins are linked into every program by default (a
  static Qt links the default platforms), dolly is the default, and Qt's own rule picks xcb
  first when `DISPLAY` is set. No patch: Qt already falls back to the next platform when one
  cannot start. `QT_QPA_PLATFORM` chooses.
- Qt looks for X's libraries only on the systems it lists (`X11_SUPPORTED`):
  `-DQT_FIND_ALL_PACKAGES_ALWAYS=ON`, upstream's switch, has it look on Dolly with no patch.
- double-conversion (bundled) lists wasm32 and not wasm64 among the targets whose floating
  point is IEEE's and stops with `#error`: the patch adds `__wasm64__`, as Chromium's and
  premake's ports do.
- Precompiled headers off (`BUILD_WITH_PCH=OFF`): cc does not take `-fpch-instantiate-templates`.
- `-pthread` in `CMAKE_C_FLAGS`/`CMAKE_CXX_FLAGS`, as Dolly's other threaded CMake builds:
  CMake's FindThreads finds pthread's functions in the unthreaded libc (stubs) and adds no
  flag, and Qt's tools then miss `pthread_attr_setinheritsched` and `sem_timedwait` at the
  link. A Qt program's own build needs the same flag.
- Static xcb takes `-lXau -ldolly-sockets` (`CMAKE_EXE_LINKER_FLAGS`, as sdl2-x11's build):
  ECM's FindXCB links each library alone, and Qt's configure test links them. A program gets
  them through libxkbcommon-x11's pkg-config target, which the xcb plugin links.

## Findings outside demos/qt (for the integrator)

- **CMake's AUTOMOC needs threads.** `cmake -E cmake_autogen` (AUTOMOC, AUTOUIC, AUTORCC: Qt's
  own build and every Qt program's, Ladybird's) runs its jobs on a `std::thread` pool
  (`cmWorkerPool`); the cmake package is built without `-pthread`, so the thread's constructor
  throws ("thread constructor failed: Not supported", measured with a 3-line program) and
  autogen ends with an uncaught exception at its start. A CMake built in Dolly with
  `-pthread` (same source, same flags otherwise, 4.5 min in a session) runs Qt's autogen.
  Smallest change: `demos/cmake/Dollyfile-cmake` builds with `-pthread` and declares
  `threads@0`; cmake-build, its one installer, declares it already. It rebuilds every image
  built from cmake-build.
- **libxkbcommon's grammar needs byacc's backtracking.** It has `%destructor`, which byacc
  takes only when built with `YYBTYACC` (configure's `--enable-btyacc`: `btyaccpar.c` for
  `yaccpar.c`); the yacc package is built without. `Dollyfile-libxkbcommon` builds byacc so
  in /tmp from the same source; the smaller change is the yacc package built that way (two
  words of its makefile), then libxkbcommon USEs it.
- The xcb-util and libxkbcommon packages are generic X client libraries; they live in
  demos/qt so as not to rebuild x11-libs and everything above it, and could move to demos/x11.
