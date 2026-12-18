# SDL2's driver on aretha's header and nested spaces; /dev/win and DOLLY_WINDOWS take aretha's name in the same rebuild

- STATUS: CLOSED
- PRIORITY: 450
- TAGS: sdl2,aretha,tina

## The owner (17 December 2026)

"I want nothing SDL related on cher" (09:20): SDL programs leave the cher image; this task's SDL part
is for the images that keep them (cher-phone, desktop). And "wm ... that name shouldn't be used
anymore" (08:51; the program is cher now): aretha@0's manager file `wm` (/dev/win/wm) takes another
name in this task's rename, `manager`: host/aretha/aretha.h, the kernel side, tina's Manager and
its comments, cher's comments, demos/cher/test/spaces.c.

## State (17 December 2026, 05:18)

Steps 1 and 2 written on feature/aretha-sdl (6017027f5, off round/seed-10 at 7980383f4), not yet
built: demos/tina/Dollyfile-tina (tina.h into /usr/include, with libdolly-aretha; published; its
README line), SDL_dollyvideo.c's window path on tina.h (tina_window_open in tina_space(), so a
program in nest's space opens its window there; rows, damage, read, close; DOLLY_ARETHA_CLOSE and
_SHOWN; the private enum and WIN_EVENT_BACK gone; the space variable from the header), sdl2 and
sdl2-x11 `USE` libdolly-aretha and tina; recipes re-pinned. Checked: the driver compiles with gcc
inside the round's prepared SDL2 tree (-Wall -Wextra: one sign warning, in lines this does not
touch); graph and catalog tests pass. Left: step 3 (the rename), the builds on round 16's images,
nest-browser's SDL window inside nest, and the Verify list.

## State (16 December 2026, 22:03)

Not started. Waits for `tasks/20261216-125756-tina-h` and for SDL2's next rebuild: sdl2's image and
everything that links it rebuild (the X server, the SDL demos; 32 images when
`tasks/20261215-135440-minimal-desktop` counted), so it goes into a round, not a night. Part of
`tasks/20261216-124202-modular-host-modules` (rule 7 and its Names).

## The defects in SDL2's driver (demos/sdl2/SDL_dollyvideo.c, round/seed-10)

- `:458-464` opens the literal `/dev/win/new`, `/dev/win/ID/frame` and `/dev/win/ID/events`, though
  `:631` chooses the window path by `DOLLY_WINDOWS`: an SDL program started inside `nest` (or any
  space but the root) puts its window in the root space. Reproduce: under wm, `nest gpu-window 60`;
  the window appears on wm's desk beside nest's window, not inside it.
- `:432` has its own enum, with the retired `WIN_EVENT_BACK = 66`, handled at `:541`; Back is the key
  `BrowserBack` since contract v0.
- Its comment at `:426-427` names `demos/windows` and `kernel/windows.c`, both gone.

## Steps

1. A `tina` package, `demos/tina/Dollyfile-tina`: `/usr/include/tina.h` and tina's Mojo sources under
   one directory, `USE`ing `libdolly-aretha`. SDL2's build is its first user outside cher's own
   source tar; cher-build, mojo-terminal and whitney's tests then take tina from the package instead
   of copying its files into their tars (`demos/cher/prepare-sources.sh`,
   `demos/mojo-terminal/prepare-sources.sh`).
2. `SDL_dollyvideo.c`'s window path on `tina.h`: `tina_window_open`, `_rows`, `_damage`, `_read`,
   `dolly_aretha_record` and its types; the enum, `WIN_EVENT_BACK` and the literals go;
   `demos/sdl2/Dollyfile-sdl2` `USE`s `libdolly-aretha` and `tina` and declares nothing new (SDL
   programs' images declare `aretha@0` where they run under a manager).
3. The rename, in the same commit series, since every program that names the old spellings is
   rebuilt here anyway:
   - `host/aretha/aretha.h`: `DOLLY_ARETHA_ROOT "/dev/aretha"`,
     `DOLLY_ARETHA_SPACE_VARIABLE "ARETHA_SPACE"`. The kernel side takes its paths from the header,
     so it follows: a kernel image build and pin.
   - `demos/tina/tina/windows.mojo` becomes `aretha.mojo` (its `space()` reads the new names); the
     two `prepare-sources.sh` lists, or the package of step 1.
   - The session scripts (`export DOLLY_WINDOWS=/dev/win` in `demos/cher/Dollyfile-cher`,
     `Dollyfile-cher-phone`, `demos/mojo-terminal/Dollyfile-terminal`), `demos/cher/nest.c`'s `setenv`
     (through tina's name), the managers' man pages in `Dollyfile-cher-build`, the tests under
     `demos/cher/test`, `demos/whitney/test`, `demos/mojo-terminal/test`, `docs/display.md`,
     `host/README.md`, the READMEs of cher, tina, whitney, sdl2.
   - No alias and no second path: the old names are removed, not kept beside the new.
   What it rebuilds: the kernel image; libdolly-aretha; tina; sdl2 and every image that links SDL2
   (list them with `npm run image -- sdl2 --plan` after the edit); cher-build, mojo-terminal, cher,
   cher-phone, terminal. Not the seed, not a base image.

## Verify

`demos/cher/test/nest-browser` gains an SDL window inside `nest` (it must be in nest's space);
`sdl-cher-browser`, `sdl2-browser`, `sdl2-both-browser`; the desktop's X tests
(`demos/desktop/test/desktop-browser`); every test of cher, whitney and mojo-terminal;
`grep -rn 'dev/win\|DOLLY_WINDOWS\|WIN_EVENT' --include='*' host kernel demos docs` finds nothing.

## Done when

An SDL window opens in the space its program was started in; SDL2's driver holds no copy of the
protocol; the tree has no `/dev/win` and no `DOLLY_WINDOWS`; the tests above pass in both browsers.

## Closed (18 December 2026, 18:59)

Superseded: feature/tina-library carries SDL2's driver on tina.h and aretha's names (tasks/20261216-232328-tina-library).
