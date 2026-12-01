# A riced X11 desktop image: IceWM, Ghostty, a GUI for amy

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: demo,x11,0.1.9

The owner (2026-11-21): a riced X11 image in a parallel workstream, Ghostty as the default
terminal, a GUI for amy, applications through amy, in line with the project's philosophy.
Brief: `work/briefs-2026-11-21/x11-rice.md`. Branch `feature/x11-rice`, demo `demos/desktop`.

## State (2026-11-21, evening)

The owner saw the first screenshot (Tokyo Night, GTK 4 amy-gui) and redirected (2026-11-21):
no rounded corners anywhere, the look of Dolly's site and its terminal (ground `#262626`, text
`#e8e3d7`, yellow `#f2d45c`, Iosevka Term), and amy's GUI in Dear ImGui, in Zig. The sections
below say what replaced what; this section is rewritten at each checkpoint.

Done, on `feature/x11-rice` (with `feature/gtk-apps` merged): the image `desktop`
(`demos/desktop`) is IceWM, Ghostty, dmenu and amy-gui in Dolly's look; amy-gui (Zig, Dear
ImGui) lists the packages, installs and removes one (`amy remove`, new, with its case in
`test/amy-browser.mjs`) and opens its applications; IceWM's menu and the launcher list what
is installed from the desktop entries. `demos/desktop/test/desktop-browser.mjs` proves it
with Mousepad.

Left:

1. (Done 2026-11-21 night: ghostty-gtk rebuilt, see the last section.)
2. The clipboard: done in `desktop` by the `x11-clipboard` client ("The clipboard", below), no
   change to the page. Measured again on 2026-11-26 with the desktop image the integrator
   serves (`bc0c17eeb`), in Chromium and Firefox: a text the browser's clipboard holds is pasted
   into Mousepad with Ctrl+V, and Mousepad's Ctrl+A, Ctrl+C puts its text in the browser's
   clipboard, a pasted text and a typed one alike (`build/core-fixes-evidence/bin/mousepad-clipboard.mjs`
   in `work/core-fixes`). `x11-desktop`, the twm session, now starts `x11-clipboard` too (`fix/core-0.1.9`
   `ccbce0316`); `demos/x11/test/x11-clipboard-browser.mjs` checks it with Mousepad in the round.
3. File types: GIO finds a type's programs in `update-desktop-database`'s cache; run it after
   installs once the GTK apps agent's `desktop-file-utils` exists.
4. The session's time zone and the visual's coverage in the round (Findings).
5. amy-gui draws its first frames for the size it asked for when IceWM gives it another
   (SDL's X11 driver hears of the size at the next event); the instant click, Escape in an
   IceWM menu and `icesh list` (Findings).
6. The image's recipe is 650 lines, most of them XPM rows (the frame's 32 one-pixel pieces):
   a `home/` directory in the demo, staged as an archive, would hold the same files as
   files.
7. Notifications need D-Bus (none in Dolly).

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
- **The look is Dolly's site** (owner, 2026-11-21; first it was Tokyo Night's colours, which
  read as a web app): the ground, the text, one yellow for titles and the focus, the muted
  grey, Iosevka Term for every word (the `display` package's, already in every image), square
  corners, one-pixel lines, no shadow or gradient. Said five times, once a toolkit: IceWM's
  theme, GTK 3's and GTK 4's `gtk.css` (one set of rules, `border-radius: 0` on everything),
  Ghostty's configuration (its 16 colours are the page's terminal's: black the ground, yellow
  the accent, bright black muted, the rest the text), dmenu's options, amy-gui's ImGui style.
- **The wallpaper is drawn** by a cairo program as its package is built (`wallpaper.c`,
  `desktop-wallpaper`), at the session's 1600 by 900: a night sky over flat ridges in the
  site's greys, sparse dim stars and a small yellow moon, low in contrast (owner, 2026-11-21:
  a low-key picture like the first, blue one; a dot tile in between was too bare). xcompmgr
  stays a package of `demos/x11` and left the image: no shadows.
- **The launcher is dmenu 5.3** with a script of the configuration (`~/.icewm/launch.slop`):
  the desktop entries' names in, the chosen entry's `Exec` started. dmenu is a terminal's
  kind of launcher, takes its look from options, and is two C files over libXft.
- **Every window has IceWM's frame**: Ghostty with `window-decoration = server`, amy-gui
  without a header bar. One renderer draws the title bars, the borders (the accent around the
  active window) and the close button, from one theme; GTK's client-side frames looked
  different in each toolkit (libadwaita's, and GTK's own white `solid-csd` border).
- **amy-gui is Zig over Dear ImGui** (owner, 2026-11-21; first it was GTK 4 in C, commit
  `cba07becc` to `fa1679ec3`). It runs `amy` with `posix_spawn`, reads its output from a
  non-blocking pipe between frames, and finds a package's applications among the files
  `/etc/dolly/files/NAME` records. A frame is drawn for an event and ten a second while amy
  runs, not sixty a second: SDL's software renderer redraws the whole window.
- **Zig calls ImGui through cimgui**, upstream's generated C API, not through C++: Zig
  imports C headers and has no C++ interop to measure. cimgui has a tag for every ImGui
  release, `1.92.9b` among them, the `imgui` package's version, so the binding is upstream's
  at a pin and matches the ImGui source the package already stages. The SDL_Renderer backend,
  which cimgui does not bind, needs no binding: ImGui's backends take `IMGUI_IMPL_API`, and
  `extern "C"` there gives their functions C linkage (cimgui's own build does the same).
  Measured on the host with Zig 0.17: `translate-c` turns `ImGuiContext` into an opaque type
  and then cannot hold `ImGuiIO`, which points at it; the two fields amy-gui sets are set by
  twelve lines of C (`amy-gui-io.c`).
- **The C++ is compiled by `c++`, the Zig by `zig build`**: ImGui, cimgui and the backends
  into a static library over `sdl2-x11`, and Zig's link goes through a `cc` that links as
  C++ with SDL2 and the X libraries, as ghostty-gtk's recipe does.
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
- **The clock is UTC.** Nothing gives a session the page's time zone: `runtime@0`'s clocks
  are UTC seconds, the kernel's environment (`kernel/dolly.c`) has no `TZ`, and no host
  module or page code names a zone (`grep -ri timezone kernel page host process include`:
  nothing). musl reads `TZ` as a POSIX string without zone files, so `export TZ=JST-9` in the
  session's start-up works. The smallest contract that would serve it: the page puts `TZ`
  in the environment a session starts with, as it puts `LANG` (a POSIX string from
  `Intl.DateTimeFormat().resolvedOptions()` and the offset). Not done: an interface.
- **Xlib had no locale data**, so no client's locale was supported: Xt warned, SDL's window
  had no title (amy-gui's title bar and taskbar button were empty) and dmenu ended with
  "XOpenIM failed", in the C locale too. `x11-locale` is the data, made from libX11's `nls`
  directory as its Makefile makes it, a package `desktop` installs: titles and dmenu work
  with it (measured). `x11-desktop` does not install it. Xaw's "Unable to load any usable
  fontset" stays: the server has only `fixed` and `cursor`.
- **A press and its release in the same instant** (Playwright's `mouse.click`) left amy-gui's
  button pressed: IceWM holds a press on a client to raise it and replays it, and the
  release never came to SDL. A press held 120 ms, as a hand's is, arrives whole; GTK's
  buttons took both. Not investigated further.
- `ps | sed 's/ .*//'` gave an empty word for a padded line and `kill ''` ended the session's
  process group, IceWM and Ghostty with it: the test selects with awk now. (Whether Slop's
  `kill` should refuse an empty operand is the core's question.)
- **X images on the changed visual** (red at `0xff0000`), tested here in Chromium and Firefox:
  `x11-desktop` (twm, xclock, xeyes, xterm, imgui-x11 on `sdl2-x11`, by `x11-browser.mjs`),
  ghostty-gtk on it (`ghostty-gtk-browser.mjs`), `desktop` (IceWM, Ghostty, amy-gui, dmenu,
  Mousepad). For the 0.1.9 round to cover: the programs that draw through `x11-window`
  (Godot's editor and games, PhotoCraft: they swap bytes they copied before, and need a GPU
  run), `gtk-apps-browser.mjs` (galculator, GPicView), and the workbench video's Neovim in
  Ghostty.

## X11 applications in amy-gui (owner, 2026-11-21)

The rule: a package is an X11 application when its recipe keeps a desktop entry, a `FILE
/usr/share/applications/NAME.desktop` row. That is what the menus, the launcher and amy-gui
already read after an install; before it, amy knew only a package's index row. So the row
ends with a tab and the entries' names where a recipe has them (`scripts/generate-routes.mjs`;
the two other writers of an index copy descriptions through `indexDescriptions`, and the
field with them), `amy applications` prints `NAME ENTRY.desktop...` for those rows, and
amy-gui's "x11 applications" filter is the names it prints. A recipe that keeps its entry in a
`FOLDER` row is not seen; none does. `ghostty-gtk` has no entry of its own until it is
rebuilt: `ghostty-desktop` is the row that shows.

## Speed (2026-11-21, the owner: "the performance is HORRIBLE", "even just moving the mouse is slow")

Measured by `demos/desktop/test/desktop-latency.mjs`: the page's clock from an input sent to
the page to the display's next frame (`data-frame-sequence`), headless, 1600 by 900, the
browser pinned to processors 4-7 and 12-15 while the machine's load was 11 to 15.

- **The pointer was the cost.** kdrive drew its software sprite into the screen, so every
  motion was a frame: the damaged rectangles blitted, then SDL's driver copying the whole
  1600 by 900 frame and setting its alpha, the page copying it again, setting its alpha again
  and `putImageData`. Sixty moves in a second over the bare wallpaper were 61 frames
  (Chromium) and 59 (Firefox); the page's own cursor moved at once and X's sprite trailed
  it. Now the pointer is SDL's system cursor, which the Dolly driver maps to the page's
  cursor kinds (`display@0`'s `set_cursor`, as Wine's desktop uses it), Xsdl draws no sprite,
  maps a client's font cursor by its glyph (remembered at `CreateGlyphCursor`) and tells
  clients the last of the motions read at one waking. The same sixty moves: 2 frames and 1
  (IceWM's clock, once a second). The driver's alpha pass is gone (the page's stays).
- The rest, before and after (the change does not touch them; Chromium / Firefox):
  a key in Ghostty 32 / 54 ms and 32 / 51 ms; a key in Mousepad 15-23 / 17 ms and 29 / 16 ms;
  the menu 12-28 / 30 ms and 16 / 38 ms; a screen of `ls -la /usr/bin` in Ghostty 37-48 / 92 ms
  and 23 / 66 ms; a drag of Ghostty's window 47 / 40 and 45 / 43 frames a second (the test
  moves the pointer 30 to 40 times a second); unpinned Chromium under the load: the same
  within a few milliseconds, a key in Ghostty 48 ms.
- Starts, from the frames' times (Chromium): Ghostty's window by 1.1 s and its prompt by 2.3 s;
  Mousepad 0.8 s; PCManFM 0.7 s; amy-gui 0.23 s.
- Frames nobody asked for: IceWM's clock redraws once a second, Ghostty every 0.6 s and GTK
  3's text cursor every 0.4 s: each a whole frame through the page.
- **Ghostty's 0.6 s frames are not a blinking cursor.** `cursor-style-blink = false` is read
  (`termio/Termio.zig`: the terminal's blinking mode is off) and the cursor stays drawn. But
  the renderer's cursor timer (`renderer/Thread.zig`, `cursorTimerCallback`) runs every 600 ms
  whatever the mode, flips its flag and wakes the renderer, which updates and draws a frame;
  the Dolly patch then redraws no row, since none changed, and still hands GTK the surface,
  so the window is put to the server again: two frames each 0.6 s that show nothing new. The
  fix is in `ghostty-dolly.patch` (do not present a frame whose rows all match, or do not arm
  the timer while the mode is off): with ghostty-gtk's next rebuild, a `bigbuild`.
- **In a window** (Chromium on a private Xvfb, drawn by the GPU, pinned to processors 5-7 and
  13-15 while the 0.1.9 round ran, load 13 to 14), beside a headless run at the same moment:
  sixty pointer moves 2 frames and 2; a key in Ghostty 43 ms and 61 ms; a key in Mousepad
  29 and 16 ms; the menu 28 and 23 ms; a drag 40 and 39 frames a second; a screen of output
  in Ghostty 60 and 60 ms. A window costs nothing the headless page does not; what moved
  the numbers that night was the round's load on three processors. The clock stops at
  Dolly's frame, not at the monitor: no capture of the screen was taken.
- No V8 trace was taken, the pointer being found by counting frames.
- Over the target: Firefox's key in Ghostty (51 ms; softpipe's frame) and its screen of
  output (66 ms).

## The clipboard (2026-11-21, night)

Measured first: the page already takes the user's paste (Ctrl+V, Shift+Insert) as a paste,
writes its text to `clipboard@0`'s mailbox, and then sends the chord's keys to the program
holding the input lease, when some program holds the clipboard (`host/input/input.mjs`,
`deliverPaste`). Nothing held it in an X session, so the text was typed into the terminal's
input instead and no key reached an X client. So no change to the page was needed: a
holder was.

- **`x11-clipboard` is an X client, not code in Xsdl.** It holds `clipboard@0` and owns
  CLIPBOARD, as X's clipboard managers are clients: Xsdl stays free of Dolly and of
  selections (owning one inside the server is what VNC servers carry some hundreds of lines
  for). The paste's Ctrl+V reaches the focused program through Xsdl as a key; the program
  asks the selection's owner, and the answer is the mailbox's text read then. A program's
  copy: the client asks for its targets and its UTF-8 text, writes the text to the mailbox
  (the page offers it to the browser inside the user's key press) and, where the copy was
  text alone, takes the selection back, so the next paste is answered from the mailbox,
  which a paste made in the browser has just filled. A copy that offers more than text
  (PCManFM's files) keeps its selection; the client then looks at the mailbox five times a
  second and takes the selection when the page has written a text it did not.
- Proved in `desktop-browser.mjs`, Chromium and Firefox: the browser's clipboard pasted into
  amy-gui's search field (SDL's X11 clipboard) with Ctrl+V, and the field's text copied with
  Ctrl+C read back from `navigator.clipboard`.
- Left: the page's Paste button (a touch device) sends the chord's `v` with a Control
  modifier and no Control key, which an X client reads as a plain `v`. (2026-11-25, desktop
  agent: the button shows only beside the buttons of a touch@0 holder, and no program on the
  desktop sets buttons (only `demos/speech/voice.c` does), so the case does not arise there;
  nothing was changed.) PRIMARY (the middle
  button) is not joined; texts over 256 KiB (the mailbox's size) are not offered.

## The GTK applications' branch (2026-11-21, night)

- Merged up to `6f748c7dd` (Emacs in a GTK 3 window, `desktop-file-utils`, Mousepad and PCManFM
  without their root warnings), built here: the filter for X11 applications lists nine,
  `emacs-gtk` among them. The image installs `desktop-file-utils` and runs
  `update-desktop-database` as the session starts; amy-gui runs it after an install or a
  removal (amy runs nothing after one).
- **Not merged: the branch's tip** (Poppler and Evince, the URW fonts, mtPaint). It changes
  `gtk-build` (SVG and XPM for gdk-pixbuf), which repins `ghostty-gtk`, and ghostty-gtk does
  not rebuild in a `build` slot: `desktop` could not be built here after it. It merges once a
  round has rebuilt ghostty-gtk (a `bigbuild`); icewm, libxft, dmenu and the wallpaper then
  rebuild on the new `gtk-build` too, a few minutes each.

## Ghostty rebuilt (2026-11-21, 23:40)

In a `bigbuild` slot (9 GB): 1110 s on three processors, peak 5998 MiB. One rebuild for three
things:

- **The cursor timer** (`ghostty-dolly.patch`, `renderer/Thread.zig`): the renderer is woken at
  its 0.6 s tick only for a cursor that blinks. Six idle seconds with Ghostty focused were
  about 26 frames before (the clock's 6 and two each 0.6 s, from the frames' times of the
  evening's runs) and are 6 after, in Chromium and in Firefox: the clock's alone.
- **`gtk-runtime`** in place of the package's own schemas and `fonts.conf`, and **its desktop
  entry and icons** in the package: `ghostty-desktop` is gone.
- **On the GTK applications branch's tip** (merged: Poppler and Evince, the URW fonts, mtPaint,
  Geany, SVG and XPM in gdk-pixbuf): IceWM, libXft, dmenu and the wallpaper are rebuilt on its
  `gtk-build`. The image installs Evince and `urw-base35-fonts` and is 190 MB.

Tests on it, Chromium and Firefox: desktop, ghostty-gtk, x11, gtk-apps.

## xcompmgr removed (2026-11-22)

The package is gone from `demos/x11`: it left the image when the owner ruled shadows out, no
test installed it and no recipe built with it (`demos/packages.test.mjs` failed the round's
source suite on it). What was measured stays above: it composites on Xsdl through Composite,
Damage and Render, unchanged, should a compositor be wanted again.

## No pointer at all (2026-11-22, the owner: "I dont see a mouse at all now")

`718110eae` took the server's sprite away and left Xsdl's `SDL_ShowCursor(SDL_DISABLE)`, which
had hidden the page's cursor while the server drew its own: no pointer was drawn by anyone.
No test saw it, a screenshot holding no cursor. Measured as the display element's computed
CSS `cursor` with the pointer resting there, Chromium (Firefox the same after):

| | before | after |
| --- | --- | --- |
| the wallpaper | none | default |
| the taskbar | none | default |
| Ghostty's text | none | text |
| amy-gui's list | none | default |
| amy-gui's search field | none | text |

The line is gone, and `desktop-browser.mjs` asserts the five. A cursor Xsdl does not know by
its glyph is the arrow; so is one a client made invisible on purpose (not told apart).

## One build, standalone or through X (owner, 2026-11-23)

The owner: "ideally they can run both 'standalone' and also through X, using
the same 'base'": one build of a program that draws straight to the page
(display@0, input@0) or is a window on the X server, chosen at start. Where the
desktop's programs stand; no work on it here yet.

- SDL programs: not yet at start. There are two libSDL2: the `sdl2` package has
  Dolly's video driver alone, `sdl2-x11` upstream's X11 driver "in place of
  Dolly's", on paths of its own. A program links one, so the choice is made
  when it is built. SDL chooses among the drivers one library holds at start
  (`SDL_VIDEODRIVER`): one libSDL2 with both drivers would give the choice the
  owner asks for. What that needs: the X11 driver's libraries (x11-libs,
  sockets@0) in every SDL program's link, and its XFixes mismatch stays out.
- amy-gui: ImGui over SDL's renderer, linked with `sdl2-x11`: X only today. It
  uses nothing of X itself, so with one libSDL2 of both drivers it runs both
  ways unchanged.
- Ghostty: two builds of one source: the framebuffer one (the `ghostty`
  package, Dolly's terminal) and the GTK one (`ghostty-gtk`), an X client.
- GTK applications (Mousepad, PCManFM, Evince, the others): X only; GTK has no
  backend for Dolly's display.
- Xsdl is the server: Dolly's driver alone, by its nature.

This round's changes tie nothing further: the wait added to SDL's Dolly driver
(SDL_WaitEvent sleeps in input@0's read) is in that driver alone and changes no
program's choice; the X server's threads are the server's.

## Reactivity (2026-11-22/23, the owner: "more reactive to hovering", "a select box on the desktop ... super snappy")

Measured with `demos/desktop/test/desktop-latency.mjs` (the page's
`data-frame-sequence` clock: from the event to the frame the page painted),
headless, 1600x900, Chromium / Firefox; `build/rice-evidence/idle.mjs` for the
processor time of the browser's processes over 30 idle seconds.

The desktop is PCManFM's (`pcmanfm --desktop`): it draws the wallpaper and the
box a drag selects with; a right press is IceWM's menu. `icewmbg` is gone.

Xsdl's input, three variants of one tree:

| | 8 ms poll (before) | adaptive poll (8 ms, 2 ms for a second after input) | input thread |
|---|---|---|---|
| pointer arriving on a taskbar button | 16-17 ms (Chromium) | 14 / 14 ms | 10 / 8 ms |
| the menu, Super+Space | 16 ms | 15 / 16 ms | 12 / 12 ms |
| a menu's next item | 15 ms | 15 / 13 ms | 12 / 11 ms |
| a key in Mousepad | 29 ms | 15 / 15 ms | 14 / 18 ms |
| a key in Ghostty | 32 ms | 33 / 36 ms | 44 / 30 ms |
| pointer arriving on amy-gui's button | 29 ms | 17 / 26 ms | 24 / 17 ms (13 in another run) |
| a selection box, a step every 12 ms | | 57 / 55 frames a second | 57 / 53 |
| one more step of the box | 25 ms | 22 / 4 ms | 7 / 3 ms |
| idle desktop, of one processor | | 3.3 / 7.5 % | 4.0 / 3.5 % |

The thread is kept: 3-5 ms ahead on hover and menus, level elsewhere (Ghostty's
and amy-gui's rows are within their noise), no polling. Xorg is built with
`-Dinput_thread=true` for its input lock; Xsdl starts a thread of its own that
sleeps in `SDL_WaitEvent` and queues under that lock, and a byte in a pipe
wakes the server (Xorg's own input thread waits on descriptors, and SDL's
window has none: it is not started). SDL's Dolly driver gained the wait
(`WaitEventTimeout`: input@0's read with a timeout), which repinned the
recipes over sdl2; x11-desktop and desktop declare threads@0 for the server.

Findings:

- input@0 and touch@0 have no wait in common: with a touch lease held (every
  image of the sdl2 package) the wait is cut into sleeps of 50 ms, 4 ms for two
  seconds after a finger, with the touch read between them. Smallest contract
  that would end it: touch records through input@0's read, or one wait over
  both leases.
- After a pause, a second copy may follow the first after 4 ms, not 16: GTK
  draws a menu in two parts 4-10 ms apart (the GTK agent's trace), and the
  second waited a whole interval. By when the answer is whole (the last frame
  of its burst), without / with, Chromium and Firefox: Mousepad's File menu
  30 and 46 ms / 30 and 29; the pointer arriving on amy-gui's button 80 and
  81 / 71 and 70; one more step of the select box 36 and 36 / 21 and 35; a key
  in Ghostty 59 and 64 / 57 and 62; a window's drag 48 and 52 frames a second
  either way. Kept. A first frame is not moved by it. The page paints a frame
  at the first animation frame after it is published (`FramebufferPresenter`):
  no frame of delay of its own, read from the code, not measured.
- The input's way (the GTK agent's trace of the 8 ms poll build had about
  20 ms between the page's event and Mousepad starting to work). The least of
  nine samples waited least for the page's animation frame and holds the
  input's way to the program, its work, the server's copy and the page's
  paint together; Chromium, the build of 4a8c8dbc6: the pointer arriving on a
  taskbar button 4 ms, IceWM's next menu item 3 ms, a key in Mousepad 10 ms,
  Mousepad's File menu 11 ms, amy-gui's button 11 ms, a key in Ghostty 32 ms.
  So the way from the page to an X client is under 3 ms now; the medians (12,
  12, 14, 14, 22, 36 ms) are those plus the wait for an animation frame.
  Ghostty's 32 ms are its own (it draws with softpipe).
- Early keys and the desktop's launchers: `tasks/20261123-132255-desktop-early-keys`
  (closed: the test's mistake; the launchers show).
- The idle desktop's frame a second: IceWM's clock (below, fixed).
- The file manager's taskbar button opens a window of the desktop's process.

## Ghostty's cost a key (2026-11-24)

The GTK agent's trace: a character costs 2-5 frames, 5-9 at screen size; the
cost doubles with the window; a thread starts at every key. Where the frame
goes: the renderer shades only the rows that changed, but then reads the whole
target back (`glReadPixels`), hands GTK a new texture of the whole window, GTK
paints all of it with cairo and puts the whole image to the X server, through
a socket of 64 KiB a direction (sockets@0): a window of 3 MB is some fifty
writes, each a call into the kernel and a wake of the reader.

Baseline, the build of 494956b2a, 20 keys 0.3 s apart in a shell, by V8's
sampling of every thread (`build/rice-evidence/trace-keys.mjs`; a thread's time
in the one function it waits in is left out), Chromium, load 15-19:
3.6 frames a key; at work a key: the kernel's Worker 37 ms (calls 3.9 ms,
their answers 5.3 ms, the display's paint 5.6 ms), Ghostty's busiest thread
22 ms, the X server 9.7 ms, another of Ghostty's 7.8 ms.

With the rows that changed alone read back and named to GTK as the texture's
update region (load 24): 1.3 frames a key; the kernel's Worker 24.6 ms, the X
server 3.4 ms, Ghostty's busiest thread 26.8 ms (its own work, not the put). The
whole window had gone through the socket in pieces and the server copied each
as a frame. By the latency script, a key is whole on the page at 48 ms where it
was at 64 (Chromium), 49 for 65 (Firefox); the first frame is no earlier (48
for 36): it used to be a piece of the window, now it is the answer.
The build that keeps function names failed: wasm-opt cannot read the DWARF 5
some linked objects carry. Not pursued.

The socket's buffer (sockets@0 holds 64 KiB a direction, two buffers a
connection allocated as it connects: at most 8 MiB for the kernel's 64
connections; 1 MiB a direction would be 128 MiB). Tried at 1 MiB with the
runtime alone rebuilt, maximized windows, an Enter that scrolls, two runs each
interleaved by build, load 23-27:

| | 64 KiB | 1 MiB |
|---|---|---|
| Ghostty, numbered lines scrolling: frames a key | 4.3, 4.6 | 3.5, 3.5 |
| its busiest thread, at work a key | 152, 152 ms | 146, 154 ms |
| the second | 52, 58 ms | 49, 50 ms |
| Mousepad, Enter in a document: frames a key | 1.4, 1.3 | 1.4, 1.3 |
| its busiest thread | 17.9, 16.1 ms | 16.9, 17.0 ms |

About a frame a key fewer where a whole window is put, nothing else: not
worth 16 times the memory. No kernel change. (GTK 3 repaints what changed, so
Mousepad's key is no whole-window put; none was found for a GTK 3 program.)

The scroll (a maximized window, `seq 1 300`, then an Enter that scrolls it).
With function names (a build linked without `-s` and `-g`, wasm-opt run by
hand with `-g`: the name section stays and there is no DWARF for it to choke
on): the renderer's thread is at work 147 ms a key, all of it softpipe shading
fragments in its interpreter (`fetch_src_file_channel`, `exec_vector_unary`,
`util_format_r8g8b8a8_srgb_pack_rgba_float`, `tgsi_exec_machine_run`,
`shade_quads`); a scroll changes every row, so every pixel was shaded, the
clear among them: softpipe has no scissored clear, Mesa draws one as a quad.
Mesa is a release build, without wasm SIMD (not changed: it would repin Mesa
and all that GTK builds on it).

Now the rows a frame shows are compared with the frame last exported, whose
pixels are kept, wherever a row stands: a scroll moves the kept rows in one
copy and shades the rows that came in, the cursor's and the two at the edges
(their pixels reach into the padding); a frame that differs everywhere is
drawn without a scissor. Runs of 20 keys, load 20-27:

| | before | after |
|---|---|---|
| scroll of numbers: the renderer's thread a key | 147, 152, 152 ms | 39, 42, 37 ms |
| the kernel's Worker | 59, 52, 58 ms | 62, 61, 56 ms |
| frames a key | 4.5, 4.3, 4.6 | 4.8, 4.8, 4.5 |
| a key in a small window: Ghostty's busiest thread | 27 ms | 25, 21 ms |

(The build before could not be alternated with the one after: the catalog
keeps one snapshot of a package, and the names build had replaced it.) A
scroll of dense text (`ls -la`) costs the renderer 60-63 ms after; not
measured before. By the latency script, Chromium: a key whole on the page at
32 ms (64 at first, 48 with the bands alone); a screen of output whole at
164 ms (197, 232). The kernel's Worker is the busiest thread of a scroll now:
the window still goes to the server whole.

The socket's buffer again, on the scroll as it is now (a whole window put a
key), 64 KiB and 1 MiB alternated twice with the runtime alone rebuilt, load
14-22: frames a key 4.2, 4.3 against 3.5, 3.5; the kernel's Worker at work a
key 45.3, 47.4 ms against 39.8, 44.2; the renderer 30.4, 32.5 against 30.2,
31.2. So a larger buffer saves under a frame a key and about a tenth of the
kernel's time on a whole-window put, and nothing elsewhere. Not taken: at
1 MiB a direction the kernel's bound for 64 connections is 128 MiB where it is
8, and a buffer grown on demand would still be most of that for an X server
and its clients. A put of 5.6 MB is six writes at 1 MiB and ninety at 64 KiB,
yet the frames fall by one: the count of writes is not what the frames follow.
What would act on it is not sending the window: a shared image between a
client and the server (MIT-SHM, which Dolly's server is built without).

## The idle frame a second (2026-11-24)

IceWM's clock, though it shows no seconds: it ticks every second and copied
its picture to its window at every tick, whether its text had changed or not
(`YClock::picture` answered a tick with "show", whatever `draw` did, and
`draw` began from "drawn"). Found by removal in a running session: without
x11-clipboard and without PCManFM's desktop the frame stays; IceWM restarted
with `TaskBarShowClock=0` gives 0 frames in 10 s; another `TimeFormat`
changes nothing; the X server alone draws none. No preference stops it short
of hiding the clock, so `icewm-dolly.patch` has the clock shown when its text
changes (two lines in `src/aclock.cc`).

Idle desktop, 30 s, the processor time of the browser's processes
(`build/rice-evidence/idle.mjs`): Chromium 30 frames and 6.2, 6.1 % of one
processor (load 27-30), now 1 and 0 frames and 5.1, 5.4 % (load 16-17);
Firefox 30 frames and 9.9 %, now 0 and 8.1 %. The frames are gone; most of
the idle time is not theirs (not traced further: x11-clipboard looks at the
page's clipboard every 200 ms, and the page itself).

## The owner's four requests (2026-11-24, `tasks/20261123-225436-desktop-owner-1124` on main)

1. **A desktop icon opens at a double click**, without libfm's "execute or
   open" question: `~/.config/libfm/libfm.conf` sets `quick_exec=1`.
2. **IceWM's menu follows the pointer**: `MenuMouseTracking=1` (without it an
   item is chosen only while a button is held, so the first stayed lit). The
   test hovers the third item and finds it lit and the first not.
3. **Minimize, maximize and close on every title**, in the rice's look: XPM
   pictures of 22 by 22 (a bar, a square, a cross, and the restore's two
   squares), yellow on the active title, grey on the others, drawn on the
   title's ground, not on a transparent one: a transparent pixel of a title
   button let the click through to the window below. The test clicks each on
   Mousepad: maximize, restore, minimize (the taskbar button brings it back),
   close.
4. **Keys the browser takes first.** Playwright's keys are synthetic: they
   reach the page's listeners whatever the browser would do with a real key,
   so they cannot answer which chords a person's key presses deliver.
   `build/rice-evidence/keys.mjs` sends real key events through XTEST
   (`sendkey`, 50 lines of C over libXtst) to Chrome 156 and Firefox 155 (Playwright's) in
   windows on a private Xvfb, clicks into the page before each chord, and
   records what the page's first `keydown` listener saw and what the browser
   did (closed the page, opened one, went fullscreen). Results
   (`keys-*.txt`, `keys2-*.txt`): the page gets every chord tried except
   Ctrl+W, Ctrl+Shift+W, Ctrl+T, Ctrl+N, Ctrl+Shift+N, Ctrl+Tab,
   Ctrl+Shift+Tab, Ctrl+PageUp and PageDown (both browsers), Alt+F4 (Chromium
   closes the window), Ctrl+Shift+T, Ctrl+Shift+P, Ctrl+Q and Ctrl+Alt+Tab
   (Firefox). Of those that reach it the page keeps four for itself (its
   capture listeners, which the probe's runs before): F11 its fullscreen
   (where Escape is the browser's), Ctrl+Shift+C its own copy (the display
   module's `claimsKey`: Ghostty's copy on that chord never reached Ghostty,
   which the test's first run found), Ctrl+Shift+F its indicators and
   Ctrl+Shift+S the session's save. The Xvfb has no window manager, so
   the system's own keys are not measured: Super (every desktop system),
   Alt+Tab, Alt+Esc, Alt+Space and Alt with F keys (Windows, GNOME, KDE),
   Ctrl+Esc, Ctrl+Alt+T, Ctrl+Alt+Del, Ctrl+Alt+Tab and Ctrl+Alt with arrows
   or F keys are left alone as theirs.
   Decided (with the integrator): no Keyboard Lock and no change to the page;
   the desktop's keys are Ctrl+Alt with a letter, a digit or Enter, each
   measured to reach the page in both browsers: Enter Ghostty, R the
   launcher, P amy-gui, M the menu, N the next window, H minimize, F
   maximize and restore, W close, 1 to 4 the workspaces. IceWM's 67 other
   defaults (and its five modifier-and-button bindings) are unbound in
   `preferences`, `Win95Keys=0` (Super alone opened the menu). Ghostty's are
   cleared (`keybind = clear`, its defaults for tabs, splits and windows lie
   on Ctrl+Shift+T, Ctrl+Shift+W, Ctrl+Tab) but for copy (Ctrl+Insert,
   Ghostty's other default), paste (Ctrl+Shift+V, Shift+Insert: the page's
   paste chords, which it hands on), the font size (Ctrl+=, Ctrl+-,
   Ctrl+0) and the scroll (Shift+PageUp, Shift+PageDown). amy-gui binds no
   key; its search field edits with Dear ImGui's keys (Ctrl+A, C, V, X, Z, Y,
   the arrows), which reach the page. The README's table lists what remains,
   and `desktop-browser.mjs` sends each of its keys and sees its effect.

Found by the test on the way:

- **Ghostty's copy kept the clipboard from the next paste.** Its default copy
  offers HTML beside the text, and x11-clipboard leaves a copy of more than
  text with its program, looking five times a second for a paste made in
  the page; the paste chord reached amy-gui before that look, so amy-gui
  pasted Ghostty's word, not the browser's text. The copy is plain text now
  (`copy_to_clipboard:plain`): the page's clipboard holds text alone, and
  x11-clipboard takes a selection of text back at once. The race stays for a
  program whose copy offers more (PCManFM's files).
- A click on the taskbar button of the window that has the focus minimizes
  it (IceWM): after Ctrl+Alt+W the focus was Ghostty's, and the test's click
  on its button hid it. The test clicks into the window instead.

Verified on the build of these changes, headless: `desktop-browser.mjs` three
runs in each browser (Chromium 94, 93, 90 s; Firefox 101, 97, 92 s), before
them two runs each of requests 1 to 3 alone; `x11-browser.mjs` and
`amy-gui-alone-browser.mjs` in both. The catalog stays narrowed to the 64
images this tree builds (`build/rice-evidence/images.txt`): the whole one
would rebuild what sdl2's and amy's earlier changes repin, the round's work.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): the `desktop` image, IceWM, Ghostty, amy-gui.
