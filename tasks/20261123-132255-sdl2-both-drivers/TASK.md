# One libSDL2 with Dolly's driver and X11's, chosen at start, so SDL programs run standalone and on X

- STATUS: OPEN
- PRIORITY: 130
- TAGS: sdl2,x11,display,0.1.9

The owner (2026-11-23): apps should run "both 'standalone' and also through X, using the same
'base'". SDL programs cannot today: `sdl2` holds only Dolly's driver (`display@0`/`input@0`) and
`sdl2-x11` only the X11 one, and a program links one of them (the X11 desktop agent, 2026-11-23).
amy-gui links `sdl2-x11` and uses nothing of X itself.

## Done when

One `sdl2` package carries both drivers. A program chooses at start through `SDL_VIDEODRIVER`
(x11 when DISPLAY is set, Dolly's otherwise). amy-gui and one other SDL program pass their tests
both ways, in Chromium and Firefox, and the packages it repins are listed.

## First step (the X11 desktop agent, 2026-11-24, feature/x11-rice)

The `sdl2-x11` package's libSDL2 holds both video drivers. SDL tries them in
the order of its table, X11 before Dolly's (`sdl2-dolly.patch`): with an X
server named by DISPLAY the program is its client, without one X11's driver
finds no display and Dolly's takes the page; `SDL_VIDEODRIVER=x11` or `dolly`
names one. `sdl2` (Dolly's driver alone) is as it was. Proven with two programs,
each one build, in Chromium and Firefox:

- `demos/sdl2/test/sdl2-both-browser.mjs`: a fixture compiled once over
  `sdl2-x11` draws on the page and reports `dolly`, then is a window of Xsdl
  and reports `x11`.
- amy-gui: `demos/desktop/test/amy-gui-alone-browser.mjs` (no X server: its
  list on the page) and the desktop test (a window of the X server).

Found on the way, fixed in `sdl2-dolly.patch`: SDL declares
`XRefreshKeyboardMapping` and `XSetWMHints` to return nothing, Xlib returns
int, and WebAssembly traps on the call (as with XFixes). The first key an X
server sees sends its clients a MappingNotify: an SDL client that was already
running, amy-gui among them, ended there with "function signature mismatch".
The desktop had hidden it: a key was always pressed before amy-gui started.
A scan of SDL's table against Xlib's headers by return type finds these two.

What it repinned: `sdl2` (the patch is shared) and with it every recipe below;
`sdl2-x11`, `imgui-x11`, `amy-gui`, `x11-desktop`, `desktop`.
`sdl2-x11`, `imgui-x11` and `amy-gui` now declare display@0, input@0 and
touch@0 beside sockets@0, and `sdl2-x11` installs libdolly-display, -input
and -touch.

## What the move under the name `sdl2` needs

The library: `sdl2` built as `sdl2-x11` is now, with audio on, on `sdl2`'s
paths (`/usr/lib/libSDL2.a`, `/usr/include/SDL2`); it then installs `x11-libs`
and declares sockets@0. `sdl2-x11` goes; `imgui-x11` folds into `imgui`.

Every program linked with it then imports sockets@0 (X's transport; local to
the kernel, no browser authority: `docs/browser-boundary.md`), and its link
names X's libraries after `-lSDL2`:
`-lXcursor -lXrandr -lXi -lXfixes -lXrender -lXext -lX11 -lxcb -lXau -ldolly-sockets`
(or `pkg-config --static --libs sdl2`). Per recipe over `sdl2`:

| recipe | change | images that rebuild and must declare sockets@0 |
|---|---|---|
| `demos/sdl2/Dollyfile-sdl2` | both drivers, x11-libs, sockets@0 | all below |
| `demos/sdl2/Dollyfile-sdl2-image`, `-mixer`, `-ttf` | pin; sockets@0 | their users' |
| `demos/sdl2/Dollyfile-imgui` | pin; sockets@0; takes over `imgui-x11` | `deep-hedger` |
| `demos/fingers/Dollyfile-fingers-build` | link line, sockets@0 | `fingers` |
| `demos/classicube/Dollyfile-classicube-build`, `-agent` | link line, sockets@0 | `classicube` |
| `demos/rts/Dollyfile-rts-build`, `-seven-kingdoms` | link line, sockets@0 | `rts-arena` |
| `demos/deep-hedger/Dollyfile-deep-hedger-build` | link line, sockets@0 | `deep-hedger` |
| `demos/xonotic/Dollyfile-xonotic-build`, `-xonotic` | link line, sockets@0 | `xonotic` |
| `demos/zero-ad/Dollyfile-zero-ad-deps`, `-engine` | link line, sockets@0 | `zero-ad` |
| `demos/x11/Dollyfile-xorg-server` | Xsdl names Dolly's driver (it is the server, and may start with DISPLAY set) | `x11-desktop`, `desktop` (they declare it) |
| `demos/desktop/Dollyfile-amy-gui`, `demos/sdl2/Dollyfile-imgui-x11` | to `sdl2`'s paths | `desktop`, `x11-desktop` |

Open for that step:

- Sound on X: audio@0 is fed from Dolly's video driver's event pump
  (`DOLLYAUDIO_Pump`); with X11's driver nobody feeds it. `sdl2-x11` is built
  without audio today.
- XFixes stays off (the prototype mismatch in SDL's own header for
  `XFixesSelectSelectionInput`); SDL's driver prints that RANDR is missing on
  Xsdl.
- The games' tests both ways; xonotic and zero-ad are long builds.
