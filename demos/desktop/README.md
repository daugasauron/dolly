# Desktop

A desktop on Dolly's X server ([`x11`](../x11/README.md)) that looks like
Dolly's terminal: IceWM manages the windows, Ghostty
([`ghostty-gtk`](../ghostty-gtk/README.md)) is the terminal, Ladybird
([`ladybird`](../ladybird/README.md)) the browser, dmenu the launcher, and
amy-gui a window over `amy`. Each program is a package built
inside Dolly; the image is those packages and the configuration files of a
home directory.

## Images

- `desktop`: an X session: IceWM, Ghostty, Ladybird, dmenu and amy-gui for packages.
- `icewm`: IceWM, the window manager, with its taskbar, menus and tools.
- `libxft`: libXft: text drawn with FreeType through X's Render extension.
- `amy-gui`: a window over amy that lists, installs, removes and opens packages.
- `cimgui`: Dear ImGui, its C binding and SDL2 backends, for amy-gui and system-monitor.
- `amy-categories`: amy-gui's categories and an icon per program.
- `system-monitor`: where the memory goes: the programs as a map of the budget, the kernel.
- `fullscreen-bar`: the note and top-edge bar that lead out of fullscreen on the desktop.
- `desktop-wallpaper`: the desktop's wallpaper: a night sky over ridges, drawn by cairo.
- `dmenu`: dmenu, suckless.org's menu that narrows lines as one types.

amy-gui is one scrolled list, a row a package: its small icon (the project's own, PNG, SVG or XPM,
from `amy-categories` where it is installed; drawn for Pi and Codex, whose sources ship none), its
name and what it is, then install, or open with remove beside it. Above it a search and a strip:
every package, the installed, the ones that open windows, then each category (keys c, a, i, w, and /;
the package the search names comes first, and Enter installs it or opens it).
Pi, Codex and the languages open in a Ghostty window. `fullscreen-bar` shows a note on entering
fullscreen (Ctrl+Alt+Shift+F) and, with the pointer at the screen's top edge, a bar that leaves it.

Open `/desktop/`; build with `npm run image -- desktop`.

## Use

| | |
| --- | --- |
| Ctrl+Alt+Enter, the taskbar's `Ghostty` | Ghostty |
| Ctrl+Alt+B, the taskbar's `Ladybird` | Ladybird, at its home page: the demos page of the release the image is built for, where the desktop opens it |
| the taskbar's `PCManFM` and `Mousepad` | PCManFM and Mousepad, which the image holds |
| a double click on a desktop icon | starts it |
| Ctrl+Alt+R | dmenu, the launcher: type a part of an application's name, Enter starts it |
| Ctrl+Alt+P, the taskbar's `amy` | amy-gui, amy's window |
| Ctrl+Alt+M, a press on the wallpaper | the menu: Ghostty, Ladybird, PCManFM, Mousepad, amy, Applications |
| Ctrl+Alt+N, N again with Ctrl+Alt held | the next window |
| Ctrl+Alt+H, a title's first button | minimize; the taskbar's button brings it back |
| Ctrl+Alt+Shift+F, a program's own fullscreen key | fullscreen and back: the window covers the whole screen, the taskbar too; the pointer at the top edge brings a bar that leaves it |
| Ctrl+Alt+F, a title's second button, a double click on a title | maximize, restore |
| Ctrl+Alt+W, a title's last button | close the window |
| a click in a game that takes the pointer, such as ClassiCube | the browser captures the pointer (and says so) and the mouse turns the game's view; Escape, the game's or the browser's, gives the pointer back where it was, and Ctrl+Alt+W closes the game without it |
| Ctrl+Alt+1 to 4 | workspace 1 to 4 |
| in Ghostty: Ctrl+Insert; Ctrl+Shift+V, Shift+Insert | copy; paste |
| in Ghostty: Ctrl+=, Ctrl+-, Ctrl+0 | a larger, a smaller, the first font size |
| in Ghostty: Shift+PageUp, Shift+PageDown | scroll back, forward |
| in Ladybird: Ctrl+L; Alt+Left, Alt+Right; Ctrl+=, Ctrl+0 | the address bar; back, forward; zoom in, as it was |
| on a phone: a tap, a finger held, a drag; two fingers | a click, the right button, the left button's drag; zoom and pan the desktop |
| on a phone: the bar's Keyboard, Esc, Tab, Ctrl, arrows | the phone's keyboard, typing into the window under the pointer; those keys |

These are all the desktop's keys, and each reaches the page in Chromium and
Firefox (sent as real key events to a browser window). IceWM's other defaults
and Ghostty's are unbound: Super is the system's, and Alt+Tab, Alt+F4,
Ctrl+Esc, Ctrl+Alt+T, Ctrl+Shift+T or Ctrl+Shift+W go to the system or the
browser before the page. The page keeps F11 (fullscreen, where Escape is the
browser's), Ctrl+Shift+C, Ctrl+Shift+F and Ctrl+Shift+S. An application's own
keys on Ctrl+N, Ctrl+T, Ctrl+W or Ctrl+Tab, and Ctrl+Q in Firefox, never reach
it.

`kill $(cat /tmp/.X0-pid)` in a terminal ends the server, and the page's
shell is back.

## Applications

An application is a desktop entry, `/usr/share/applications/NAME.desktop`,
with its icon under `/usr/share/icons/hicolor`: files a package installs.
IceWM's menu runs `icewm-menu-fdo` each time it opens, which reads them, so
what `amy install` brought is there, and gone when its files are. The launcher
is `~/.icewm/launch.slop`, a few lines of Slop: the names in the desktop
entries go to `dmenu`, and the entry chosen is started. amy-gui's "x11 applications" filter
leaves the packages that bring one, installed or not: those `amy applications`
prints, the rows of the index whose recipe keeps a desktop entry. amy-gui finds a
package's applications the same way, among the files `/etc/dolly/files/NAME`
records for it.

## The look

Dolly's site: its ground (`#262626`), its text (`#e8e3d7`), one yellow
(`#f2d45c`) for titles and the focus, Iosevka Term for every word. No corner
is round and no line wider than a pixel; nothing has a shadow or a gradient.
IceWM's theme, GTK 3's and GTK 4's style sheets, Ghostty's configuration,
dmenu's options and amy-gui's ImGui style each say so in their own words;
IceWM frames every window (Ghostty asks for the server's decoration), and the
wallpaper ([`wallpaper.c`](wallpaper.c)) is a night sky over flat ridges in the
same greys, with a small yellow moon.

## How it is built

- [`Dollyfile-icewm`](Dollyfile-icewm): IceWM 4.2.0 from its release tag, by a
  Makefile that states what its CMake project would find: text by libXft,
  images by libpng, libjpeg-turbo and libXpm.
  [`icewm-dolly.patch`](icewm-dolly.patch) starts programs and menu generators
  with `vfork`, since Dolly has no `fork`; their children only set up and exec. It takes the standard's
  `swap` in place of its own template, which libc++'s swaps would also find.
- [`amy-gui/amy-gui.zig`](amy-gui/amy-gui.zig) runs `amy list`, `amy install
  NAME` and `amy remove NAME`, shows what they print and keeps no state of its
  own. It calls Dear ImGui through cimgui, upstream's C binding, at the tag of
  the `imgui` package's version: [`Dollyfile-cimgui`](Dollyfile-cimgui)
  compiles ImGui, cimgui and the SDL2 backends with `c++` over `sdl2-x11`. The core's
  `zig` compiles the program to C against [`amy-gui/c.zig`](amy-gui/c.zig), what it uses of
  [`amy-gui/amy-gui.h`](amy-gui/amy-gui.h) as translate-c wrote it, and `cc` the rest.
  [`amy-gui/amy-gui-io.c`](amy-gui/amy-gui-io.c) sets two fields of a structure
  Zig's translation of the header cannot hold.
- [`Dollyfile-dmenu`](Dollyfile-dmenu): dmenu 5.4, unchanged, with upstream's
  default `config.h`: the colours and the font are options.
- [`Dollyfile-desktop`](Dollyfile-desktop) holds the configuration: IceWM's
  theme (a flat look, with the frame's pieces and the title's buttons as small
  XPM files), preferences, keys, toolbar, menu,
  window options and the launcher in `~/.icewm`, GTK's settings and style
  sheets in `~/.config/gtk-3.0` and `gtk-4.0`, Ghostty's in
  `~/.config/ghostty`, with what a new terminal prints first, and Ladybird's
  home page in `~/.config/Ladybird/Settings.json` and its bookmarks, sites that
  send CORS headers, in `Bookmarks.json` beside it. Ladybird draws with GSK's
  cairo renderer: GTK finds no GL on Dolly's X server, and softpipe would
  shade a window's every pixel each frame (70 ms for 1280 by 800, measured).

## Limits

- IceWM's session manager, `icewm-session`, is not built (it supervises its
  programs through `fork`): the image's start-up script starts PCManFM's desktop,
  `icewm` and Ladybird. Restarting IceWM from its menu, which a change of theme does, is
  not offered.
- The clock shows the browser's time zone (the runtime's, with the rules of
  `tzdata`); `export TZ=Asia/Tokyo` before `icewm` in `/etc/dolly/init.slop`
  sets another.
- No notifications (their protocol is D-Bus, which Dolly has none of) and no
  tray applets; IceWM's CPU, memory, network and battery applets read `/proc`.

Test: `node demos/desktop/test/desktop-browser.mjs [chromium|firefox ...]`;
`node demos/desktop/test/desktop-latency.mjs` prints what an input costs.
