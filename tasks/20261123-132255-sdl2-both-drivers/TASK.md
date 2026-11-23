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
