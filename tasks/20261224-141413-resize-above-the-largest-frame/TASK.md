# The resize event names a size the GPU then refuses

- STATUS: OPEN
- PRIORITY: 250
- TAGS: phone,gpu,display,input,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** The same four demos, held upright. Each drew 5 to 8 frames and ended with `a frame: Invalid argument`.

**Measured** (24 December, 14:05 to 14:10, Chrome's phone emulation, 390x844 at scale 3). `dolly_display_acquire` gives 1170 x 2304. The event `SURFACE` that follows gives the canvas's own size, here over 2,304 high; a frame of that size is refused with EINVAL. At 412x850 and scale 2.625 (2,231 high) the same kind of demo ran, which is why nobody of us saw it before. All four failed, once each.

**Where.** `programs/ghostty/display.c`, line 595: the display stops at 4096 x 2304. `host/input/input.mjs`, line 472, `pushSurface`: doesn't. `host/gpu/worker.mjs`, line 684, refuses. tina (`leases.mojo`) already fits the size by one factor for the programs built on it; programs in C each have to know it.

**What it would unlock.** Programs that follow the resize event, on phones with tall screens and in windows higher than 2,304 pixels, without each finding out for itself.

**Ways to do it**
1. `pushSurface` fits the size into the largest frame by one factor, and the scale with it. Points already map through the frame's size, so they stay right. It changes what the event says: "the canvas's size in device pixels" would hold only up to the limit.
2. Say in `input.h` beside `SURFACE` that a frame may be at most `DOLLY_DISPLAY_MAX_WIDTH` x `DOLLY_DISPLAY_MAX_HEIGHT` and that the program fits it. Costs nothing and helps whoever reads it.
3. Raise the limit: the display's two buffers in Wasm memory grow with it.

**How to know it's done.** A program that takes the event's size as it comes draws on at 390x844 and scale 3.
