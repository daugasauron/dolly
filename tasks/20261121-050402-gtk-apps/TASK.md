# GTK applications for the X11 desktop: GTK 3 beside GTK 4, a text editor, a calculator and the rest

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: gtk,x11,packages,0.1.9

The owner (2026-11-21): "I want to move more applications to be usable in gtk". Applications a
user of the X11 desktop wants, as GTK windows, each built inside Dolly from its upstream release,
installed by amy with its desktop entry and icon. Branch `feature/gtk-apps`
(`work/briefs-2026-11-21/gtk-apps.md`).

## State (2026-11-21, 23:45)

Done: GTK 3 as a package and nine applications on it, each installed by amy in `x11-desktop`
with its desktop entry and icon: Mousepad (text editor), galculator (calculator), GPicView (image
viewer), PCManFM (file manager, which starts the others for a file's type), Emacs's GTK build
(`emacs-gtk`), Evince (document viewer, PDF through Poppler), mtPaint (image editor), Geany (programmer's editor
that builds with Dolly's cc) and NetSurf (web browser over the HTTP broker). `poppler` (its tools), `urw-base35-fonts`,
`desktop-file-utils`, `librsvg2.40`, `libhandy`, `adwaita-icon-theme-legacy` and
`shared-mime-info` are packages. gdk-pixbuf reads PNG, JPEG, XPM and, in GTK 3 programs, SVG.
`demos/gtk-apps/test/gtk-apps-browser.mjs` passes in Chromium and Firefox.

Left, of what the programs print (measured 2026-11-21, after `-rdynamic` and the loaders): no
GModule critical and no gdk-pixbuf warning in any of them. Still printed: GLib's "Failed to
create file monitor … Unable to find default local file monitor type" once in Mousepad and Evince
(GSettings' keyfile backend watches its file; no switch, and GLib has no monitor without
inotify); Mousepad's message that its plugin directory is not found; PCManFM's "~/Templates
doesn't exist" and two GTK warnings of deprecated style properties in its own CSS. Emacs,
galculator and GPicView print nothing.

Left, of the work: `gtk-build` changed (gdk-pixbuf's XPM loader and the SVG hook), so
`libadwaita` and `ghostty-gtk` are repinned (`872414125`). `libadwaita` is rebuilt over it here;
`ghostty-gtk` is not: its Zig build reached 5,744 MiB and the 6 GiB build slot ended Chrome
("Target crashed", 2026-11-21 20:55), so it needs the round's larger slot, and its test was not
run on the new `gtk-build`. Ghostty gets SVG icons only if its link names the loader
(`demos/gtk/README.md`). Each program grew about 6 MB with `-rdynamic` and the SVG loader
(GPicView 15.8 to 22.0 MB, PCManFM 16.8 to 23.0 MB, Emacs 33.9 to 40.0 MB).

For the X11 desktop agent (passed on by the integrator, 2026-11-21): `ghostty-gtk` installs
`gtk-runtime` in place of its own `fonts.conf` and `gschemas.compiled`; its GTK settings name
the icon theme (`gtk-icon-theme-name = AdwaitaLegacy`); a proportional font; `~/.config` in the
session's home; the X server holds `clipboard@0` (Findings: the clipboard); a desktop that
installs packages runs `update-desktop-database` after it, once a `desktop-file-utils` package
exists (Findings: default applications).

When the seed's libc takes `AT_NO_AUTOMOUNT` (the integrator's branch, for the 0.1.9 round):
remove the `statx` wrapper from `demos/gtk/Dollyfile-gtk3`, its library, the `sed` on
`gdk-3.0.pc` and the README's sentence, and rebuild `gtk3` and the applications.

## Decisions

- **GTK 3 first, as the `gtk3` package beside GTK 4.** The desktop applications written in C with
  no Rust or Vala in their build are GTK 3's: Mousepad, galculator, gpicview, PCManFM, Emacs's GTK
  build. GTK 4's (GNOME's) are Rust (Loupe, Papers), Vala (Calculator) or need libadwaita with
  tinysparql, gnome-desktop and libspelling (Text Editor, Files). GTK 3 is one build of 3.24.52
  `FROM gtk-build`, over the same GLib, pango, cairo, gdk-pixbuf and X libraries: no second copy.
- **ATK from at-spi2-core with `-Datk_only=true`**, the stub library; GTK 3's X11 backend also
  links the accessibility bridge (`atk-bridge-2.0`), which is at-spi2-core's D-Bus half and needs
  libdbus and a bus Dolly has not: `gtk3-dolly.patch` removes the dependency and its one call.
- **`gtk-runtime`**: fontconfig's configuration, GTK 3's and 4's schemas compiled, hicolor's
  `index.theme`. `ghostty-gtk` carries the first two itself with GTK 4's schemas alone: installed
  after a GTK 3 program it would replace `gschemas.compiled` with one that lacks GTK 3's file
  chooser schema. It should install `gtk-runtime` in place of its own two files (the X11 desktop
  agent's recipe).
- **A program's own schemas** cannot go into that file (a package is files, no step runs when amy
  installs it): Mousepad is configured with a data directory of its own
  (`--datadir=share/mousepad`), where its build compiles its schema and which Mousepad itself adds
  to `GSETTINGS_SCHEMA_DIR`; the desktop entry and icons are copied to `/usr/share`.
- **Order, by cost and value**: (1) Mousepad, a text editor: Meson, needs GtkSourceView 4 and
  libxml2 (a package already). (2) galculator: nine C files, no dependency beyond GTK 3.
  (3) an image viewer (gpicview) and an icon theme with PNGs, which GTK 3 needs for toolbar and
  file chooser icons (Adwaita's are SVG, whose loader is librsvg, Rust). (4) a file manager
  (PCManFM with libfm, or Thunar). (5) Emacs's GTK build: Emacs already runs in xterm, its
  configure runs in the host's container and would need GTK's headers there, and its build is the
  catalog's longest at `-O0`; the new categories are worth more per hour. (6) a document viewer
  needs poppler or MuPDF first.
- Meson's `i18n.merge_file` needs GNU gettext's `msgfmt`, which Dolly has not: Mousepad's patch
  installs its desktop entry untranslated. Every GNOME or Xfce application's build will ask the
  same; a `gettext` package would remove these patches (autotools with gnulib: not small).

## Measured (2026-11-21, 16 cores, other agents building)

- `gtk3` builds in 5.5 minutes with its staging (686 Meson steps; snapshot 17.0 MB); the round
  of the three applications, GtkSourceView and gtk-runtime over a built `gtk3` took 180 s, two
  builds at a time. Snapshots: `gtksourceview4` 4.1 MB, `gtk-runtime` 0.8 MB, `mousepad` 23.4 MB,
  `galculator` 21.1 MB (its program exports every symbol, for GtkBuilder), `gpicview` 15.8 MB.
  Each program holds its own GTK, statically.
- In `x11-desktop`: amy installs the three and galculator's window is drawn 10 s after the
  command in Chromium, 12 s in Firefox; Mousepad's window 5 s after its command.
- `fstatat(AT_FDCWD, "/", &s, AT_NO_AUTOMOUNT)` returns -1 with `EINVAL` (a program built with
  `cc` in the session): task `20261121-055631-statx-automount`. With the `gtk3` package's
  wrapper Mousepad opens, edits and saves the file.

## Findings

- A static library's GResource bundle is registered by a constructor in an object nothing
  names, which the link leaves out: Mousepad trapped at start (`null function`, in
  `g_menu_model_get_n_items` on the menu its bundle should hold). `link_whole` does not help:
  `cc` moves `-Wl,--whole-archive` away from its archive (task
  `20261121-055631-cc-whole-archive`). The program exports the bundle's function instead.
- A trap's stack has no names (cast emulation; no name section), but a program linked with
  `--export-dynamic`, as GModule's pkg-config file asks, exports its functions: the export
  section names the frames.
- Meson asks pkg-config for a static GTK's private libraries (libepoxy) only with
  `--prefer-static`; a `cc` command needs `pkg-config --static`.
- GTK 3 prints two GModule criticals at start, as GTK 4 does (`dlopen(NULL)` in a program
  without `-rdynamic`: `tasks/20261113-101500-ghostty-gtk-leftovers`). galculator, linked
  `-rdynamic`, prints none, and GtkBuilder finds its handlers by name.
- GLib finds no local file monitor (no inotify): `g_file_monitor_file` polls every five seconds,
  and GSettings' keyfile backend warns once that it cannot watch its file. Mousepad's schema
  override (`monitor-disabling-timer=6000`) keeps it from asking to reload after its own save,
  which it did with upstream's 500 ms.
- The clipboard between programs (measured 2026-11-21, Chromium, with an Xlib program built in
  the session that asks for a selection): X's selections and GTK work. After "Copy Display
  Value" galculator owns CLIPBOARD and answers `UTF8_STRING` with `42` and `TARGETS` with ten
  atoms; Mousepad owns PRIMARY for a selected word and answers `UTF8_STRING` and `STRING`; a
  word selected in one Mousepad or in xterm is pasted into another Mousepad by the middle
  button. What fails is Ctrl+V: the page takes it (and Shift+Insert) as the user's paste while a
  program holds the input lease (`host/input/input.mjs`, `programPaste`) and delivers the
  browser's clipboard as text, nothing where that is empty; the key never reaches the X server,
  so no X client asks for CLIPBOARD. The X server holds no `clipboard@0`: with it the page
  sends the chord as keys, and a server that also owns CLIPBOARD for the page's text and writes
  what a client copies would join the two clipboards (as XWayland and XQuartz do). That is
  `demos/x11/xsdl`, the X11 desktop agent's.
- GLib starts a child by `posix_spawn` only where the caller gives no child setup function, no
  working directory and `G_SPAWN_LEAVE_DESCRIPTORS_OPEN` with `G_SPAWN_DO_NOT_REAP_CHILD`
  (`glib/gspawn-posix.c`, `fork_exec`); every other `g_spawn_async` forks, which Dolly has not.
  libfm's launcher is patched to that form (`libfm-dolly.patch`); its terminal, custom action
  and thumbnailer launches are not.
- GLib's programs that use no GObject need cast emulation too (`update-mime-database`: "function
  signature mismatch" at its first hash table callback): `glib-2.0.pc` does not ask for it, only
  `gobject-2.0.pc`; the program's own link names `--dolly-cast-emulation`.
- Packages carry no GTK setting or style (the owner, 2026-11-21: the desktop's theme is the X11
  desktop agent's). The legacy Adwaita icons are installed by `gtk-runtime` and used once the
  desktop's `/etc/gtk-3.0/settings.ini` says `gtk-icon-theme-name = AdwaitaLegacy`; until then
  GTK 3 shows its own stock icons and its missing-image mark for the rest.
- Default applications: GIO takes the programs that name a file type from
  `/usr/share/applications/mimeinfo.cache`, which `update-desktop-database` (desktop-file-utils)
  writes from the installed desktop entries; without it `gio mime text/plain` says "No default
  applications" with Mousepad's entry installed (measured), and PCManFM asks which program to
  use. amy runs nothing after an install, so no package can keep that cache true, as none can
  keep `gschemas.compiled`. The `pcmanfm` package names this demo's programs in
  `/usr/share/applications/mimeapps.list`, which GIO reads beside the cache; the mechanism that
  serves every package is a step after install (the amy GUI's, or the session's start).
- menu-cache's client library ends the program (`g_error`) where its daemon is not installed,
  and starts it by `fork`: PCManFM died at "Open with" and at a double click on a file without a
  default application, until `menu-cache-dolly.patch`.
- sockets@0 refuses every `setsockopt` (`ENOPROTOOPT`); PCManFM treats a refused `SO_REUSEADDR`
  on its local socket as fatal and ended without a word or a window. Linux takes the option on a
  local socket and does nothing with it; taking it in `host/sockets/client.c` would be the
  smallest contract that needs no patch (the owner's design).
- Dolly's files are all executable (no permission bits): libfm's check for an executable text
  file did not get in the way of opening `note.txt`.
- Emacs's GTK build (2026-11-21): configure runs in the Emscripten container, where no GTK or X
  library exists. With pkg-config's answers stated and nothing else, every link check made after
  configure had added GTK's libraries failed, for libc's functions too: `config.h` lost
  `HAVE_SNPRINTF`, `HAVE_SELECT`, `HAVE_POSIX_SPAWN` and forty more, Emacs built its own
  `snprintf` over libc's, and musl's gettext, called by GTK, ended Emacs at start ("Invalid
  format operation %.*s%.*s/%s/%s.mo"). With empty archives under the libraries' names the
  configuration differs from the terminal build's by the X and GTK definitions alone
  (compared). Xlib's five functions that Emacs otherwise replaces by reading `Display`'s
  private fields are stated (`llvm-nm` on `libX11.a`).
- `emacs-gtk` is 33.9 MB (the program, cast-emulated, and its dump); its build takes the
  bytecode of the `emacs` package and is about four minutes after staging, where `emacs` compiles
  all Lisp. Upstream's Makefile writes `charprop.el` again in any build and calls `chmod` on an
  existing one: the recipe removes the two files it would `chmod`.
- Mousepad and PCManFM warn of the root account on `geteuid() == 0` with no setting: patched out
  (the integrator, 2026-11-21). galculator and GPicView have no such check; libfm's file
  properties let user 0 edit any file's owner, which is true here.
- SVG (2026-11-21): gdk-pixbuf 2.44 reads SVG through glycin (Rust, a sandboxed process a
  format) or a loader module (librsvg's): neither exists in a static Dolly program. Weighed:
  today's librsvg (Rust, with its C API by cargo: the Rust toolchain's chain, an unknown port,
  hours) against librsvg 2.40.21, the last in C, with libcroco (53 C files, built in two
  minutes). A smaller reader (nanosvg, plutosvg) would not do: GTK recolours symbolic icons by
  wrapping them in an SVG that uses XInclude and CSS classes, which only librsvg implements.
  Chosen: 2.40.21, unmaintained since 2020, reading pictures the image itself installs.
  gdk-pixbuf has no way to register a loader that is linked in, so `gdk-pixbuf-dolly.patch`
  adds one (weak references to the loader's two entry points). A weak reference pulls nothing
  out of an archive: the program's link names the symbol, through `gdk-3.0.pc`.
- `cc -c` takes one source a command; Dolly's `c++` refuses `-fno-check-new`; Meson's
  `cc.find_library('z')` finds nothing, since `cc` lists no search directories (Evince).
- Meson passes `-Wl,--export=NAME` from a pkg-config file to the link, and the object that
  defines a hidden NAME is kept (GtkSourceView, libhandy); `-Wl,--undefined=NAME` in
  `libhandy-1.pc` did not keep libhandy's resource object in Evince (its themes were missing and
  `hdy_init` asserted), though the same form keeps the SVG loader through `gdk-3.0.pc`. Not
  explained.
- Evince 48 needs libhandy, which carries a copy of GTK's progress tracker under GTK's names
  (renamed by `-D`, as libadwaita's five helpers are).
- The "Failed to create file monitor … Unable to find default local file monitor type" warning
  (read in GLib 2.90.1, 2026-11-21): GLib has no polling backend to select. Its local monitors
  are implementations of the `gio-local-file-monitor` extension point, which
  `GIO_USE_FILE_MONITOR` chooses among: inotify, kqueue, FEN, Windows, each a kernel's. Dolly's
  GLib has none. `GPollFileMonitor` is not at that extension point: `g_file_monitor_file` falls
  back to it by itself (which is why Mousepad's own file is watched, every five seconds), and
  `g_file_monitor_directory` has no fallback. The warning is the keyfile settings backend's
  directory monitor (`gkeyfilesettingsbackend.c` prints the file's name for it); its file
  monitor polls. Nothing to switch on: silence needs a directory monitor, so either a change
  notification in Dolly's substrate (inotify's shape, the owner's design) or a polling
  directory monitor registered at the extension point, which upstream does not have. The same
  lack is why PCManFM does not see another program's change to an open directory until it
  reloads (libfm takes its dummy monitor).
- PDF fonts (2026-11-21): `urw-base35-fonts` (Artifex's 20200910, the 35 OpenType files, 3.2 MB)
  with a fontconfig file of the PostScript names. Measured in Evince at 180%: the word of a
  page that names Helvetica without holding it was drawn in Iosevka with its letters run
  together (three runs of ink), and is drawn in Nimbus Sans with five. Upstream's fontconfig
  files also make the URW fonts sans-serif, serif and monospace; they are not installed, and
  `gtk-runtime`'s configuration appends the terminal's font to every family list, so the
  windows' text is unchanged (compared in the test's screenshots).
- GLib's child watches never fired (2026-11-21): `sigaction` refuses `SA_NOCLDSTOP`, task
  `sigaction-nocldstop`, measured with a probe program; the `gtk3` package wraps it meanwhile.
  `emacs-gtk-pkg-config` states it too; configure's cc leaves `--wrap` out, since its stub
  libraries have no wrappers.
- NetSurf GTK (2026-11-21): the Wine demo's prepared release plus `frontends/gtk`, compiled by
  cc loops (about 800 files, five minutes on three cores), linked with libcurl. First run:
  its error page for the refused home page; then the Wine fixtures' page with style sheet,
  PNG and JPEG drawn at the exact pixel counts that demo's test expects. Its front end
  defines `gettext` itself, a duplicate of libc's in a static link:
  `--allow-multiple-definition` keeps the program's. A recipe added while an image build ran
  broke that build's pin stage ("unknown directive"): new recipes wait for the build too.
- NetSurf asked `www.google.com/favicon.ico` at start (its built-in provider list); with the
  package's `SearchEngines` it asks no provider (no such request in the page's console,
  2026-11-21). By hand under the page's default policy, Chromium: `netsurf-gtk` opened
  `https://slopshare.dev/`, followed its redirect to `/v0.1.8/` and drew the landing page
  ("Done (0.3s)"); screenshot `build/gtk-apps-evidence/netsurf-home.png`, not in git.
- Geany (2026-11-21): 295 Meson targets in about three minutes; one patch of 124 lines. GLib
  starts a program by `posix_spawn` only without a working directory and with
  `G_SPAWN_LEAVE_DESCRIPTORS_OPEN`, so the patch has `/bin/sh` change directory. F9 on a C
  file: `cc` ran, its messages were read, "Compilation finished successfully" came once the
  child watch worked.
- An archive tool was measured and left: Xarchiver starts archivers at six places by
  `g_spawn_command_line_sync` (fork here), adds files with a working directory, and reads
  GNU tar's `-tvf` columns, which Dolly's tar (sbase) does not print. It needs a GNU tar or
  bsdtar package first.
- mtPaint (2026-11-21) relies on common symbols: its headers define some 300 variables in
  every file, and upstream's configure passes `-fcommon` to GCC 10 and clang 11 or later.
  Dolly's cc refuses `-fcommon` (wasm has no common symbols). `--allow-multiple-definition`
  alone links, and keeps the first definition met, a zero one: `can_zoom`, 1 in `canvas.c`,
  was 0, and the zoom box divided by it ("divide by zero" at start). The recipe turns the
  headers' definitions into declarations with sed and links one file of the unchanged
  headers last. Built in under two minutes; the binary is 22.7 MB.
- galculator defines `prefs` in two files (a common symbol until GCC 10); wasm has none:
  `-Wl,--allow-multiple-definition`.
- GTK 3's meson builds its file print backend as a module (`cc -shared` links it); the package
  does not keep it, since a static program cannot load it.
- The `packages-02`, `-03`, `-04`, `-06`, `-07`, `-08` and `-11` tasks describe work that is
  in main and built in 0.1.8 (`gtk-build` installs those packages); their State sections say
  done and they are still open: for the integrator to close.

## Standalone and X from one build (the owner's question, 2026-11-23; not built)

"One build that can draw straight to the page or be an X window, chosen at start." GDK is
made for that: a GTK library holds several backends and takes one at start (`GDK_BACKEND`, or
the first whose display opens), and no application is rebuilt differently for it. Read from the
sources in `.cache`, lines of C under `gdk/`:

| backend | GTK 3.24.52 | GTK 4.24.1 |
|---|---|---|
| x11 | 28,989 | 27,245 |
| wayland | 20,154 | 20,827 |
| broadway | 8,940 | 8,162 |

- **Broadway as it is does not fit.** It is upstream's backend for a browser, and the smallest:
  `broadwayd` is a web server that sends drawing over a WebSocket to its own JavaScript in a
  page. Here that is a listening socket the page would connect to and a second script with
  its own canvas: a path around `display@0` and the broker, which the porting rules exclude.
- **A GDK backend on `display@0` and `input@0`** is the fitting one, and Broadway is the
  measure of its size: some 8,000 to 9,000 lines for GTK 3 and as many again for GTK 4, since
  the two GDKs differ. Smaller here than there, where no protocol is serialized: a toplevel is
  a cairo image surface presented with `display@0`, events are `input@0`'s records, the
  clipboard is `clipboard@0`'s. What it has to decide is what X decides today: one toplevel
  fills the page, and menus, combo boxes, tooltips and dialogs are further toplevels that the
  backend must composite itself, with their stacking, grabs and focus (Broadway does this in
  its server; a window manager does it under X). Not measured: nothing was built.
- **What exists**: `x11-window` (`demos/x11`) is a program's own X window for a platform on
  `display@0`; the other way round, a GTK program standalone today is the program with a
  private Xsdl and no window manager, which is one build already and costs the server's
  process and its frame path.
- Cost to keep in mind, from the latency work (below): under X a frame waits for the server's
  input poll (8 ms), its damage copy (16 ms) and the page's animation frame. A backend that
  presents its own surface would lose the first two; that, more than any drawing cost, is
  what standalone would buy.

## Responsiveness (the owner, 2026-11-22: "more reactive to hovering over things", "snappier")

Measured with `demos/gtk-apps/test/gtk-apps-latency.mjs`, by the clock of the desktop agent's
`desktop-latency.mjs` (an input sent to the page until the display's next frame; the last
frame before a quiet quarter second; the frames between). The stand-in session: `x11-desktop`
of this tree with `feature/x11-rice`'s pointer change (Xsdl draws no sprite) applied locally and
not committed, twm restarted with a key that zooms a window to the screen, the desktop image's
GTK 3 `settings.ini` and `gtk.css`, the text cursor not blinking. Chromium, headless, 1600 by
900, 2026-11-22 and 23. Firefox was not measured.

| first frame, ms | key | wheel notch | pointer onto a button | menu by a press | a menu's next item |
|---|---|---|---|---|---|
| Mousepad | 16-20 | 31-36 | (none in its window) | 40-51 | 15-20 |
| PCManFM | | (probe fault) | 19 | 51-62 | 21-25 |
| Evince | | 36-38 | 19-26 | 12-24 | |
| NetSurf | | 32-36 | (not measured) | 14-17 | 21-28 |
| Emacs | 27 | 32 | | 79 | 16 |

Thirty notches of the wheel in a second make 30 to 32 frames in each (46 in Emacs); a change of
the window's size answers in 10 to 32 ms. Idle, none draws a frame once the cursor does not
blink (with it, 14 frames in 5 s; GTK stops blinking after `gtk-cursor-blink-timeout`, 10 s);
Emacs blinks its own, 10 frames in 5 s.

**The applications are not the cost.** Chrome traces with V8's samples, one run of all the
measurements per application (some hundred interactions in 80 to 130 s): the application's
thread worked 0.46 s (Mousepad), 0.17 s (Evince), 0.23 s (NetSurf), 0.12 s (PCManFM), 0.69 s
(Emacs); the X server 0.33 to 0.70 s; the runtime Worker (kernel calls, `display@0`'s paint)
1.2 to 1.7 s; the page's main thread 0.04 s. Around one wheel notch in Mousepad: the program
works about 2 ms, the server blits 4 to 7 ms (`fast_path_fill`, SDL's
`Blit_3or4_to_3or4__inversed_rgb`), the paint with `putImageData` takes about 3 ms. The rest of
the 16 to 36 ms is waiting between them:

- Xsdl looks for input every 8 ms (`POLL_INTERVAL`, `demos/x11/xsdl/sdl.c`) and copies damage
  at most every 16 ms (`FRAME_INTERVAL`);
- the page paints at its next animation frame: paint samples 8 to 15 ms after the server's blit;
- a wheel notch costs about 16 ms more than a key or a hover; whether that is the browser
  holding wheel events to its frame was not tested.

A round trip to the X server is cheap: a probe program measured `XSync` at 0.10 ms and
`XQueryPointer` at 0.13 ms each in Chromium, 0.15 and 0.14 ms in Firefox, and 5,000 requests
with one reply in 2 to 4 ms. So GTK's many round trips for a menu's window do not explain a
menu's 40 to 79 ms.

**A menu's first frame is not the menu.** In Mousepad's trace, from the moment the program
starts on the press: it works at 0 to 1.6 ms and again at 4.7 to 10.7 ms (some 8 ms in all:
the bar's item, then the menu's new window and its drawing); the server copies damage at 8 to
10 ms and again at 26 to 27 ms; the page paints at 24 to 27 ms and at 41 to 42 ms. GTK draws
in two steps a few milliseconds apart, the server copies the first at once (it had been idle)
and holds the second for its 16 ms interval, so the whole menu is on the page with the second
paint, some 17 ms after the first. The tool's "first frame" (40 to 51 ms, with the wait before
the program starts) is the first of them; "settled" (56 to 69 ms, 2 frames) is the menu. A
copy made a few milliseconds after the first damage instead of at once, or again as soon as
the clients are quiet, would put both steps in one frame; a change that is measured by the
first frame alone would not show it. A test of that, thrown away after (the server's poll at
2 ms and its copy interval at 4 ms, in a local copy of `xsdl/sdl.c`): a menu's first frame
stayed at 47 to 49 ms and its settled time fell from 56-69 to 52-56 ms (Mousepad) and from
68-78 to 52 ms (PCManFM); a key 14 ms for 16-20, the pointer onto a menu's item 16-22 ms for
22-35. Nothing in GTK's settings joins the two steps:
`gtk-menu-bar-popup-delay` is 0 and animations are off.

The frames about 280 ms after a menu's item changes are probably GTK's submenu delay (225 ms
by default), an item with a submenu being among those stepped over; not confirmed.

No change to GTK or to an application came out of this: nothing measured here is theirs to
save. For the X server and the page (the desktop agent's): the input poll, the damage
interval and the animation frame are each a wait of up to 8, 16 and 16 ms in every answer.

**Both browsers, and the desktop agent's X server (2026-11-23 and 24).** The probes fixed
first: PCManFM opens a directory of 400 files (`/bin`'s 82 fit one screen), NetSurf's and
Evince's targets are their buttons. First frame / settled, ms, the stand-in on this tree's X
server (poll 8 ms, copy interval 16 ms), one run each:

| | Chromium | Firefox |
|---|---|---|
| Mousepad, a key | 16 / 43 | 24 / 235 |
| Mousepad, a wheel notch | 33 / 37 | 25 / 33 |
| Mousepad, a menu by a press | 35 / 51 | 44 / 61 |
| PCManFM, the pointer onto a button | 16 / 101 | 16 / 123 |
| PCManFM, a wheel notch | 37 / 43 | 44 / 56 |
| PCManFM, a menu by a press | 47 / 63 | 65 / 81 |
| Evince, the pointer onto a button | 15 / 82 | 19 / 102 |
| Evince, a wheel notch | 35 / 44 | 40 / 53 |
| Evince, a menu by a press | 12 / 146 | 28 / 179 |
| NetSurf, the pointer onto a button | 20 / 38 | 22 / 48 |
| NetSurf, a wheel notch | 31 / 34 | 28 / 30 |
| NetSurf, a menu by a press | 30 / 145 | 19 / 167 |

The desktop agent's server (`feature/x11-rice` 4a8c8dbc6: input thread, a second copy 4 ms
after the first), its `xsdl/sdl.c`, SDL driver and server recipe taken into the stand-in
locally and discarded after: **no gain could be shown, because the machine was loaded** (load
average 20 to 27 on 16 processors, other agents' builds). The two servers by turns, Chromium,
first frame in ms, runs new/old/new/old:

| | new | old | new | old |
|---|---|---|---|---|
| Mousepad, a key | 17 | 19 | 15 | 19 |
| Mousepad, a wheel notch | 30 | 42 | 35 | 34 |
| Mousepad, a menu by a press | 52 | 79 | 63 | 48 |
| Mousepad, the pointer onto a menu's item | 23 | 15 | 27 | 21 |
| PCManFM, the pointer onto a button | 27 | 17 | 24 | 18 |
| PCManFM, a wheel notch | 85 | 81 | 82 | 62 |
| PCManFM, a menu by a press | 84 | 53 | 112 | 54 |
| PCManFM, the pointer onto a menu's item | 25 | 15 | 31 | 14 |

A key is 2 to 4 ms sooner with the new server both times; the pointer's answers are 6 to 17 ms
later with it both times, which is the opposite of what the desktop agent measured on its own
build (hover 8 to 10 ms) and may be the load's effect on a server that now needs a second
thread woken; menus and the wheel are within their own spread. To be measured again on a quiet
machine before anything is concluded. The desktop image itself (`IMAGE=desktop`) gave nothing
to compare: IceWM's clock draws a frame a second, and the tool's places are not those of
IceWM's maximized window.

**Ghostty, a key** (2026-11-24; the desktop agent's `desktop` image at 4a8c8dbc6 read from
`work/rice`, Chromium, the machine's load average 19 to 24, so the times are high and the
counts are what to read; nothing under `demos/ghostty-gtk` was changed). Ten keys 0.6 s apart,
by the same clock, and Chrome's trace of ten more; the program is stripped, so the work is
told by thread, not by function:

| a key, per key | its window as it opens | the screen's size |
|---|---|---|
| first frame | 17 to 85 ms, mostly 35 to 55 | 34 to 77 ms, mostly 42 to 53 |
| last frame | 60 to 100 ms | 110 to 160 ms |
| frames through the page | 2 to 5 | 5 to 9 |
| the thread that draws (the busiest of Ghostty's) | 31 ms | 39 ms |
| Ghostty's GTK thread | 10 ms | 16 ms |
| the X server | 14 ms | 25 ms |
| the runtime Worker (kernel calls, the page's paint) | 62 ms | 90 ms |

- **One character is several frames, each of the whole window.** The X server's and the GTK
  thread's work grow with the window (`DollyUpdateFramebuffer`, SDL's blit; in Ghostty
  `wasm-function[34200]`, 22 ms for ten keys small and 40 ms large), and the frames a key
  costs double: the rows that changed are all that is shaded, but what is handed to GTK and
  put to the server is the window.
- **A thread is started for every key.** Each traced key has a Worker that lives about 0.52 s
  and spends 26 to 39 ms starting (its module's `onmessage`, `instantiate`), then waits in
  the same stack as a thread that stays: a pool's worker that gives up after half a second,
  which is GLib's thread pool. Keys sent 0.1 s apart, while that thread still waits, were
  not answered measurably sooner (31 to 56 ms against 23 to 72), so the frame does not seem
  to wait for it; it is 30 ms of a processor a key all the same.
- Not known: what the drawing thread's 31 to 39 ms are (`wasm-function[5531]`, `[5401]`,
  `[822]`, of which `[822]` doubles with the window: a copy or a readback). That needs a
  build with names (link without cast emulation, `wasm-opt --fpcast-emu -g` after), in the
  desktop agent's slot.

**The slow settled answers** (2026-11-24, 04:00; the stand-in with the desktop agent's X server
of `feature/x11-rice` 326aa2b18 taken locally and discarded after; Chromium; load average 27).
Each frame's time from the input, ms:

| | frames at |
|---|---|
| Evince, its menu by a press | 14, 30, 174, 201, 218 |
| NetSurf, its menu by a press | 22, 157 |
| PCManFM, the pointer onto a button | 21, 37, 117 (and its tooltip at 553) |
| PCManFM, a menu by a press | 97, 106 |

- **Evince's and NetSurf's menus: 80 ms of the settled time were the tool's.** It held the
  button 80 ms before releasing; a menu bar opens its menu at the press, these two are buttons
  and open theirs at the release. NetSurf's trace: the program works from 0 to 13 ms (the
  pressed button, painted at 17 ms), then not at all until 84 ms, the release. The tool
  releases at once now.
- **What a menu costs after the release, NetSurf: about 65 ms, of which 50 are the program and
  the X server answering each other.** From 84 to 134 ms the program works in some ten slices
  with gaps, the server between them (`WriteToClient`, `ProcMapWindow`, `ProcTranslateCoords`,
  window lookups) and the kernel's Worker waking one for the other; then the server draws the
  menu for 8 ms (134 to 142) and copies once, and the page paints at 148 to 154. One copy, one
  paint, no animation: `gtk-enable-animations` is 0 and nothing fades. A round trip measured
  0.10 ms in a tight loop, where both sides stay awake; here each side sleeps between, and
  the machine was loaded, so how much of the 50 ms is the machine tonight was not separated.
  No GTK setting shortens it: `gtk-menu-popup-delay` is for submenus (it is the frame 225 ms
  after a menu's item changes).
- Evince's popover draws three frames after the release (174, 201, 218); which thread of its
  trace is its GTK thread was not established, so the split is not known.
- PCManFM's third frame, 80 ms after the button's prelight, was not explained.

Not done: PCManFM's and Emacs's menus laid out from traces; Evince's popover; a quiet machine.

## Done

- `bb8a4f557`: GTK 3, GtkSourceView 4, gtk-runtime, Mousepad, galculator, GPicView, their test.
- `ee545424e`: where the clipboard stops; the licence document.
- `5dfd5d46a`: PCManFM with libfm and menu-cache, adwaita-icon-theme-legacy, shared-mime-info.
- `6f748c7dd`: Emacs's GTK build, desktop-file-utils, the root warnings gone.
- `bc5b960f1`: gdk-pixbuf's XPM and SVG loaders, `-rdynamic`, Poppler and Evince.
- `c6b210f65`: `urw-base35-fonts`; GLib's file monitors read.
- `622b8dbca`: mtPaint (the last commit in the 0.1.9 round).
- `0078d9445`: Geany, GLib's child watches (the `sigaction` wrapper), for the next round.
- NetSurf's GTK front end; `emacs-gtk` states the `sigaction` wrap: this commit.

## Next

## GTK leftovers built and tested (27 November, 16:20)

`feature/gtk-leftovers` (`12788841e`: GDK 3 on the page presents only frames that change a pixel;
gtk-runtime turns GTK's animations off), merged on main's `cfbe6bb70` as trial/gtk-leftovers in
work/integrate-018 and built with every image above gtk-runtime: `gtk-standalone-browser` (alone and on
X), `desktop-category-apps-browser` and `desktop-browser` pass in Chromium and Firefox. The category
apps' test took 150.7 s and 147.8 s against round 019g4's 167.6 and 168.4. It goes with the round after
019h.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): GTK 3 beside GTK 4, and Qt, for applications on X; `gtk-standalone-browser` and `desktop-category-apps-browser` passed in the round.
