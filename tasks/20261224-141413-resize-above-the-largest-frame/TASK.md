# On an upright phone at scale 3 the resize event names a size the GPU then refuses

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: phone,gpu,display,input,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Four demos (pane of glass, marbles, pouring, horn) on an emulated phone held upright. Each drew 5 to 8 frames and ended, and one stood in the shell. Many phones are held so and have scale 3.

**Measured** (24 December, 14:05 to 14:10, Chrome's phone emulation, 390x844 at scale 3, touch; one run each; horn and pouring again at 14:22, 6 frames each)

| Demo | Frames until it ended | What acquire had given |
|---|---|---|
| pane of glass | 7 | 1170 x 2304 (read on glass; the others share the page) |
| marbles | 5 | not read |
| pouring | 8 | not read |
| horn | 5 | not read |

Lying (844x390) all four ran. At 412x850 and scale 2.625 (2,231 high) chimes ran earlier today, which is why I hadn't seen it.

**What happens**
1. `dolly_display_acquire` gives 1170 x 2304: the display cuts the height off at its limit.
2. The event `SURFACE`, sent as the program takes the lease and at each resize, names the canvas's own size: CSS size times scale. Read off the page's message to its Worker (14:22, horn and pouring): 1170 x 2532, then 1170 x 2430 once the buttons are there.
3. The program follows it, as `input.h` tells it to ("at which a frame shows pixel for pixel").
4. The next `dolly_gpu_batch` returns -1 with EINVAL. The program sees "Invalid argument" and nothing of a size; the words "Invalid GPU surface dimensions" stay in the page's Worker.

**Where the 2,304 stands** (at edf841846)
- `host/display/dolly-display-0.wat`, line 83: `DOLLY_DISPLAY_MAX_HEIGHT`, with 4096 for the width. The only reason the source gives, line 75: two fixed RGBA buffers of that size in Wasm memory. The number came with the terminal's drawing (18a78351e, 29 August 2026, `include/dolly/display.h`), the GPU's copy of it with the first GPU prototype (d19df4bc4, 14 September 2026). Neither commit message says why that number. 4096 x 2304 is 16:9: made for a screen that lies (guess).
- `programs/ghostty/display.c`, lines 595 and 596: cuts width and height off, each by itself.
- `host/display/kernel.c`, line 348, and `host/display/display.mjs`, line 243: refuse more, each side by itself.
- `host/gpu/worker.mjs`, lines 684, 1020, 1440 and 1666: the same two numbers written out again. A GPU frame doesn't lie in those buffers, so their reason doesn't hold there.
- `host/input/input.mjs`, line 472, `pushSurface`: no limit.

**The limit is on the side, not on the size.** The buffers hold 37.7 MB each. An upright frame of 1170 x 2430 takes 11.4 MB.

**Who is hit**
- Ended, seen: the four above. Mended on their branches: the size fitted by one factor, the pointer needs nothing, since the page maps it through the frame's own size (`host/modules.mjs`, `framePoint`).
- The same lines were in harp, bowl (kintsugi), chimes, bells, sand figures and storm. Mended the same way before they were tried upright; with the mend all six run at 390x844 and scale 3 (15:18, branch `swarm/six-upright`). Still in the source, not tried: hall, `swarm/currents` (`room.h`) and `swarm/babel` (`hands.h`).
- Take the event's size with no limit in sight, not tried: the ports of SDL 2 (resizable windows), Qt, GTK 3 and GTK 4. What they do above it I don't know.
- Safe by their source: Blender (cuts the height off) and everything on tina, whose `leases.mojo` fits by one factor since 0.1.11, after cher had crashed on the same thing (`tasks/20261219-222123-release-0.1.11`, 01:08). So this is the second time it's been found.
- PC windows higher than 2,304 pixels, for example a 4K screen turned upright, should hit it too (not tried).

**The smallest right behaviour.** The event never names a size a frame can't have. `pushSurface` fits the canvas into 4096 x 2304 by one factor, and the scale it sends with it. Programs follow it as they do now, the picture keeps its shape, and the page shows it a little larger than pixel for pixel: at 1170 x 2430 a frame of 1109 x 2304. It is a few lines in the page's own script; the contract's sentence in `input.h` gets "or the largest frame of its shape".

**Other ways**
1. For GPU frames, limit the area and not each side: 1170 x 2430 pixel for pixel. The display's own frames could do the same, their buffers have room. More places to change, and the browser's texture limit (8,192 as a rule) comes in.
2. Say it only in `input.h`, and let every program fit for itself. That is today's state plus a sentence; twice it wasn't enough.
3. In any case let the client name the refused size on stderr, so that whoever ports a program sees more than "Invalid argument".

**How to know it's done.** A program that takes the event's size as it comes draws on at 390x844 and scale 3. No test at edf841846 has the words `deviceScaleFactor: 3`; tina's fix was tried at 393x852, by hand (its task doesn't name a test for it).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
