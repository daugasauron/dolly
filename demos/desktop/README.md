# Desktop

A desktop on Dolly's X server ([`x11`](../x11/README.md)) that looks like
Dolly's terminal: IceWM manages the windows, Ghostty
([`ghostty-gtk`](../ghostty-gtk/README.md)) is the terminal, Ladybird
([`ladybird`](../ladybird/README.md)) the browser, dmenu the launcher, and
amy-gui a window over `amy`. Each program is a package built
inside Dolly; the image is those packages and the configuration files of a
home directory.

## Images

- `desktop`: an X session with IceWM's taskbar and menus, Ghostty as the terminal, Ladybird as the browser, dmenu as the launcher and amy-gui to install packages, in the colours and the font of Dolly's site; the applications a package installs appear in the menu and the launcher.
- `icewm`: IceWM, the window manager, with its taskbar, menus, themes, `icewmbg`, `icesh` and `icewm-menu-fdo`; it needs an X server.
- `libxft`: libXft, text drawn with FreeType through the Render extension, a library for X programs the `gtk-build` toolchain builds.
- `amy-gui`: a window over `amy` in Zig and Dear ImGui: it lists, searches, installs and removes packages and opens the applications they bring; a window of the X server `DISPLAY` names, or the page itself without one.
- `amy-categories`: what `amy-gui` opens on in the desktop: its packages by category (Agents, Games, Internet, Tools, Programming, Media, Office, System), a tile each with the project's own icon (PNG, SVG or XPM; drawn for Pi and Codex, whose sources ship none) and one row of actions: install, then open with remove beside it; Pi, Codex and the languages open in a Ghostty window.
- `fullscreen-bar`: the way back from fullscreen on the desktop: a note on entering it, and a bar at the screen's top edge that leaves it.
- `desktop-wallpaper`: the desktop's wallpaper, a night sky over flat ridges in Dolly's colours that a cairo program draws.
- `dmenu`: dmenu, suckless.org's menu: it reads lines, narrows them as one types and prints the one chosen; it needs an X server.

Open `/desktop/`; build with `npm run image -- desktop`.

## Use

| | |
| --- | --- |
| Ctrl+Alt+Enter, the taskbar's `Ghostty` | Ghostty |
| Ctrl+Alt+B, the taskbar's `Ladybird` | Ladybird, at its home page, slopshare.dev |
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
| Ctrl+Alt+1 to 4 | workspace 1 to 4 |
| in Ghostty: Ctrl+Insert; Ctrl+Shift+V, Shift+Insert | copy; paste |
| in Ghostty: Ctrl+=, Ctrl+-, Ctrl+0 | a larger, a smaller, the first font size |
| in Ghostty: Shift+PageUp, Shift+PageDown | scroll back, forward |
| in Ladybird: Ctrl+L; Alt+Left, Alt+Right; Ctrl+=, Ctrl+0 | the address bar; back, forward; zoom in, as it was |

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

- [`Dollyfile-icewm`](Dollyfile-icewm): IceWM 4.1.0 from its release tag, by a
  Makefile that states what its CMake project would find: text by libXft,
  images by libpng, libjpeg-turbo and libXpm.
  [`icewm-dolly.patch`](icewm-dolly.patch) starts programs and menu generators
  with `posix_spawn`, since Dolly has no `fork`, and splits a command into
  words in the program, since libc has no `wordexp`.
- [`amy-gui/amy-gui.zig`](amy-gui/amy-gui.zig) runs `amy list`, `amy install
  NAME` and `amy remove NAME`, shows what they print and keeps no state of its
  own. It calls Dear ImGui through cimgui, upstream's C binding, at the tag of
  the `imgui` package's version; [`Dollyfile-amy-gui`](Dollyfile-amy-gui)
  compiles ImGui, cimgui and the SDL2 backends with `c++` over `sdl2-x11`, and
  `zig build` (the `zig-llvm` package) links the program on them.
  [`amy-gui/amy-gui-io.c`](amy-gui/amy-gui-io.c) sets two fields of a structure
  Zig's translation of the header cannot hold.
- [`Dollyfile-dmenu`](Dollyfile-dmenu): dmenu 5.3, unchanged, with upstream's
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
  programs through `fork`): the image's start-up script starts PCManFM's desktop and
  `icewm`. Restarting IceWM from its menu, which a change of theme does, is
  not offered.
- The clock shows the browser's time zone (`timezone@0`, with the rules of
  `tzdata`); `export TZ=Asia/Tokyo` before `icewm` in `/etc/dolly/init.slop`
  sets another.
- No notifications (their protocol is D-Bus, which Dolly has none of) and no
  tray applets; IceWM's CPU, memory, network and battery applets read `/proc`.

Test: `node demos/desktop/test/desktop-browser.mjs [chromium|firefox ...]`;
`node demos/desktop/test/desktop-latency.mjs` prints what an input costs.
