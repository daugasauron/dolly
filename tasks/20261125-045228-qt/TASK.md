# Qt 6 (qtbase) as packages: on X by xcb and straight on the page by a dolly platform plugin

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: ladybird,qt,0.1.9

The owner chose Qt for Ladybird's front end (`tasks/20261125-043324-ladybird-frontend`): upstream
deleted the GTK one, and Qt's has the bookmarks bar. Qt's qtbase is built inside Dolly from
upstream's release as static packages; one program draws on the X desktop through Qt's `xcb`
platform or straight on the page through a `dolly` platform plugin on `display@0`, `input@0`
and `clipboard@0` (`demos/qt/qpa-dolly/`), modelled on GTK 4's dolly GDK backend.

## Closed (2026-11-25)

The images (xcb-util, libxkbcommon, qtbase, qt-check, with the chain from cmake up and
x11-desktop) built in this tree, and `demos/qt/test/qt-browser.mjs` passed in Chromium and
Firefox (`build/qt-evidence/logs/test-{chromium,firefox}.log`): qt-check alone on the page
(the window filling it, a click, keys, the wheel, the menu, a dialog and its Cancel, the
location entry with the browser's clipboard both ways, Quit) and on X in x11-desktop (twm
places it, titled qt-check; a click, a key, the menu opening and closing, the location
entry). The cmake change goes in the next round; it rebuilds every image from cmake-build,
so `dist/dolly-images.mjs` here holds the 91 images of the closure the test needs. Ladybird's
Qt front end is the Ladybird agent's (`tasks/20261125-043324-ladybird-frontend`).

## Before the images (2026-11-25)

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
  screen of its own making. twm named the window "Untitled": Qt's xcb writes the title as
  `_NET_WM_NAME`, and `WM_NAME`, which twm reads, only through Xlib (`xcb_xlib`), which the
  session's build left out; the recipe now builds it in (integrator, 2026-11-25).

The integrator decided (2026-11-25): CMake with threads and byacc with backtracking
(their own commits), xcb-util and libxkbcommon as packages of demos/x11, Qt's LGPL-3.0 row in
docs/licences.md, Xlib in.

For Ladybird's Qt front end: `find_package(Qt6 COMPONENTS Core Widgets)` from the qtbase
package in a build FROM gtk-build, `qt_add_executable`; its link adds `-pthread
-lbrotlidec -lbrotlicommon`, and a link of its own keeps the plugins' registration objects
and Qt's resource objects (README's Use); its AUTOMOC needs the threaded CMake.

## Measured

- Configure 25 s, build 647 s (`ninja -j4`, the whole of qtbase's Core, Gui, Widgets, tools
  and both platform plugins), in a Chromium session.
- Installed: 110 MB (`libQt6Core.a` 14.7 MB, `libQt6Gui.a` 12.1 MB, `libQt6Widgets.a`
  13.1 MB, `libQt6XcbQpa.a` 1.0 MB, headers 8 MB), 29 MB gzipped.
- qt-check, a Qt Widgets program with both platforms linked in: 23.3 MB of wasm (Release,
  no wasm-opt).
- xcb-util's libraries 8 s, libxkbcommon 25 s (with the byacc it then built).
- As images: qtbase about 29 min (configure 64 s), peak 2962 MiB (a 6 GB build slot), a
  110.5 MB snapshot; qt-check about 3 min, peak 2355 MiB, 24.6 MB; xcb-util peak 1830 MiB,
  1.4 MB; libxkbcommon 1.2 MB. The 50 images from cmake up, these among them: 2 h 40 min,
  one at a time.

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

## Changes outside demos/qt (decided by the integrator, 2026-11-25)

- **CMake with threads** (`demos/cmake/Dollyfile-cmake`). `cmake -E cmake_autogen` (AUTOMOC,
  AUTOUIC, AUTORCC: Qt's own build and every Qt program's, Ladybird's) runs its jobs on a
  `std::thread` pool (`cmWorkerPool`); built without `-pthread`, the thread's constructor
  throws ("thread constructor failed: Not supported", measured with a 3-line program) and
  autogen ends with an uncaught exception at its start. A CMake built with `-pthread` runs
  Qt's autogen (measured in the session). It rebuilds every image built from cmake-build.
- **byacc with backtracking** (`demos/tools/Dollyfile-yacc`). libxkbcommon's grammar has
  `%destructor`, which byacc takes only with `YYBTYACC` and its `btyaccpar` skeleton
  (configure's `--enable-btyacc`).
- xcb-util and libxkbcommon are packages of demos/x11; x11-libs is unchanged.
