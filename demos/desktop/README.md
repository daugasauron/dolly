# Desktop

A desktop on Dolly's X server ([`x11`](../x11/README.md)): IceWM manages the
windows, Ghostty ([`ghostty-gtk`](../ghostty-gtk/README.md)) is the terminal,
and amy-gui is a window over `amy`. Each program is a package built inside
Dolly; the image is those packages and the configuration files of a home
directory.

## Images

- `desktop`: an X session with IceWM's taskbar and menus, a wallpaper, Ghostty as the terminal and amy-gui to install packages; the applications a package installs appear in the menu.
- `icewm`: IceWM, the window manager, with its taskbar, menus, themes, `icewmbg`, `icesh` and `icewm-menu-fdo`; it needs an X server.
- `libxft`: libXft, text drawn with FreeType through the Render extension, a library for X programs the `gtk-build` toolchain builds.
- `amy-gui`: a GTK 4 window over `amy`: it lists, searches, installs and removes packages and opens the applications they bring; it needs an X server.
- `desktop-wallpaper`: the desktop's wallpaper, a night sky over ridges that a cairo program draws.

Open `/desktop/`; build with `npm run image -- desktop`.

## Use

| | |
| --- | --- |
| Super+Enter, Ctrl+Alt+T, the taskbar's Terminal | Ghostty |
| Super+P, the taskbar's Packages | amy-gui |
| Super, Super+Space, a press on the wallpaper | the menu: Terminal, Packages, Applications |
| Super+Left, Right, Up, Down | tile the window to a half, maximize, restore |
| Super+Q, the dot in a title bar | close the window |
| a double click on a title bar | maximize, restore |
| Alt+Tab | the next window |

`kill $(cat /tmp/.X0-pid)` in a terminal ends the server, and the page's
shell is back.

## Applications

An application is a desktop entry, `/usr/share/applications/NAME.desktop`,
with its icon under `/usr/share/icons/hicolor`: files a package installs.
IceWM's menu runs `icewm-menu-fdo` each time it opens, which reads them, so
what `amy install` brought is there, and gone when its files are. amy-gui
finds a package's applications the same way, among the files
`/etc/dolly/files/NAME` records for it.

## How it is built

- [`Dollyfile-icewm`](Dollyfile-icewm): IceWM 4.1.0 from its release tag, by a
  Makefile that states what its CMake project would find: text by libXft,
  images by libpng, libjpeg-turbo and libXpm.
  [`icewm-dolly.patch`](icewm-dolly.patch) starts programs and menu generators
  with `posix_spawn`, since Dolly has no `fork`, and splits a command into
  words in the program, since libc has no `wordexp`.
- [`amy-gui.c`](amy-gui.c) runs `amy list`, `amy install NAME` and `amy remove
  NAME`, shows what they print and keeps no state of its own.
- [`Dollyfile-desktop`](Dollyfile-desktop) holds the configuration: IceWM's
  theme (a flat look, with the frame's pieces and the close button as small
  XPM files), preferences, keys, toolbar, menu and window options in
  `~/.icewm`, GTK's settings and style sheet in `~/.config/gtk-4.0`, Ghostty's
  in `~/.config/ghostty`, with what a new terminal prints first. One palette
  (Tokyo Night's) and one font (Iosevka Term) in the three, and IceWM frames
  every window: Ghostty asks for the server's decoration and amy-gui has no
  header bar.

## Limits

- IceWM's session manager, `icewm-session`, is not built (it supervises its
  programs through `fork`): the image's start-up script starts `icewmbg` and
  `icewm`. Restarting IceWM from its menu, which a change of theme does, is
  not offered.
- `xcompmgr` ([`x11`](../x11/README.md)) is installed and not started:
  `xcompmgr -c &` in a terminal composites the windows with shadows, through
  the server's Composite, Damage and Render extensions.
- No notifications (their protocol is D-Bus, which Dolly has none of) and no
  tray applets; IceWM's CPU, memory, network and battery applets read `/proc`.
- `ghostty-gtk` has no desktop entry of its own yet: the `ghostty-desktop`
  package brings it and the icons.

Test: `node demos/desktop/test/desktop-browser.mjs [chromium|firefox ...]`.
