# SDL2

SDL2 2.32.10 with a Dolly video backend over the display lease, input records
and touch records; ClassiCube, Seven Kingdoms and Airtime build on it. Each
finger on the page's canvas is one of SDL's finger events, and SDL makes its
mouse of the first one, so every program built on the package declares
`touch@0` ([input](../../docs/display.md)). A program with no touch input of
its own sets the hint `SDL_DOLLY_TOUCH` to 0 (the X server does): a finger is
then its pointer as the page makes it, with the page's long press and zoom.

## Images

- `sdl2`: libSDL2, which draws in software into Dolly's display.
- `sdl2-ttf`: SDL_ttf, TrueType text into SDL surfaces through `freetype`.
- `sdl2-image`: SDL_image: PNG, JPEG, GIF, SVG and more into SDL surfaces.
- `sdl2-mixer`: SDL_mixer: sound effects and music through `sdl2`'s audio.
- `imgui-sdl2`: Dear ImGui's SDL2 backends over the `imgui` package, and `imgui-demo`.
- `sdl2-x11`: libSDL2 with its X11 driver and Dolly's: an X window or the page.
- `imgui-x11`: upstream's ImGui example as an X client, over `sdl2-x11`.
- `gpu-window`: a window drawn on gpu@0, on the page or as an X window.

With `sdl2-x11` a program is a window of the X server `DISPLAY` names, or draws on the page without
one; `SDL_VIDEODRIVER` names `x11` or `dolly`. It sits beside `sdl2` in `/usr/lib/sdl2-x11` and
`/usr/include/sdl2-x11`.

Under a window manager of [`demos/cher`](../cher), which sets `DOLLY_WINDOWS` for the
programs it starts, Dolly's driver opens each window as a window of `/dev/win`, any number of
them, instead of taking the page's display.

`sdl2` compiles the pinned release inside Dolly ([`Dollyfile-sdl2`](Dollyfile-sdl2)) with
the backend in [`SDL_dollyvideo.c`](SDL_dollyvideo.c) and
[`sdl2-dolly.patch`](sdl2-dolly.patch). Sound plays through `audio@0` ([`SDL_dollyaudio.c`](SDL_dollyaudio.c)), so every SDL2 program and every image that runs one declares it. SDL is built without threads, by choice: its audio callback runs from the event pump (`SDL_PollEvent`, `SDL_PumpEvents` with a window open) and keeps 100 ms queued; timers (`SDL_AddTimer`) need a thread, and the timer subsystem starts without one.

Test: `npm run test:demos -- sdl2` ([`test/`](test/)).
