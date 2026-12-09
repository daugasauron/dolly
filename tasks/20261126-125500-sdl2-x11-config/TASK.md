# sdl2-x11's sdl2-config and sdl2.pc name X's archives as -l/usr/lib/libX11.a

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: bug,x11,sdl2

Seen in rts-build (2026-11-26, the `fix/rts-sdl-path` work): `/usr/lib/sdl2-x11/bin/sdl2-config --libs`
and `--static-libs`, and `sdl2.pc`'s `Libs`, print

    -L/usr/lib/sdl2-x11 /usr/lib/sdl2-x11/libSDL2.a -lm -l/usr/lib/libX11.a -l/usr/lib/libXext.a -l/usr/lib/libXcursor.a -l/usr/lib/libXi.a -l/usr/lib/libXrandr.a

wasm-ld finds no library `-l/usr/lib/libX11.a`, so a program linked with them fails. SDL's CMake
writes the X libraries it found as paths behind `-l`. The list also lacks what libX11 links (`-lxcb
-lXau -ldolly-sockets`). The consumers name the libraries themselves instead: the game's Makefile,
amy-gui's and imgui-x11's recipes, the rts test's probe. `--cflags` is right
(`-I/usr/include/sdl2-x11/SDL2`).

## Done when

`sdl2-config --libs` and `pkg-config --libs sdl2` of sdl2-x11 link a program that uses SDL, or the
package records that only its headers' flags are to be taken from them.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 26 November. Every consumer names X's libraries itself.
