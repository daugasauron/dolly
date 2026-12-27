# A slow start is lost before the program runs

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: host-modules,performance,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done:** the snow globe shows something within two seconds. **What stopped it:** some starts take 3 to 10 s, and
nothing the program does can shorten them. This continues `08-starts-that-take-seconds.md` with a second demo.

**Measured** (25 December, 03:31, `scratch-03/st6.log`; Chrome, empty profile, 1600x900, real card, load 17 to 22), eight starts:

| | last of the page's requests ended | first picture |
|---|---|---|
| first start | 5.7 s | 9.1 s |
| second | 2.0 s | 3.3 s |
| the other six | 0.25 to 0.38 s | 1.5 to 2.1 s |

Times from the navigation, by screenshots, each up to half a second late. In both slow ones the slowest single request was again `IosevkaTerm-SemiBold-page.woff`.
Against that being the only cause: in another eight (03:41, `st7.log`) three pictures came after 3.9 to 4.9 s though the requests
had ended by 0.51 s. There the time goes between the page and the picture, and I do not know on what.

**What the program can do, and does now:** a still picture before its shaders are compiled. In six pairs in turn (03:49,
`bl10.log`, filmed by the browser) the first full picture came after 0.56 to 0.63 s in five and 1.84 s in one, without it after
0.91 to 1.33 s. That takes away the 0.35 s of compiling, not the seconds above.

**Not known:** whether the font delays the page or both wait for the same thing; a quiet machine was not to be had tonight.

**Learned on the way:** the first FRAME after a window's damage is sent at once (`demos/cher/pace.mojo`), so it does not say that
the picture is on the screen; the second does. Whoever shows a still picture and then blocks the card must wait for the second.

**A way round, today:** a page of the demo's own with its first picture in it (`demos/snow-globe/public`, as the creature has). In seven
pairs in turn (04:14, `bl12.log`) the globe's picture was there after 0.28 to 0.60 s; on the image's own route after 0.88 to 3.59 s.
What it would take for all: a recipe that names a picture, which the image's route shows until its program has drawn.

**The cause, partly found** (25 December, 05:37; `scratch-03/pass-starts.md`): not the font. The page's main thread waits synchronously for the browser's GPU
process, 0.08 to 5.8 s in 20 starts, at `host/display/display.mjs:281` (a 1x1 canvas to read the palette's colours) and `host/gpu/gpu.mjs:16` (the adapter, for its name
in the corner). With both avoided the standstill was gone (20 starts each, 0.10 to 0.00 s in the median), the first picture not measurably earlier.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
