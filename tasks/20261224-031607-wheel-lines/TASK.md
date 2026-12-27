# Every program converts the wheel by itself, and some get it wrong

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: input,mojo,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `strata`, `every-moment`, `every-byte` and `time-block` each take the wheel. A record's `action` says its unit (0 pixels, 1 lines, 2 pages) and `x`, `y`
are thousandths of it. Two of the four, written by the same hand within a day, had the units backwards; nothing said so, because they were first run natively, without a wheel.

**Measured** (24 December, by reading; the wheel itself was not timed)
- Of the readers of a wheel record in the swarm's trees, one line is 40 pixels in `whitney/imgui`, `every-byte`, `time-block`, 33 in `sweep`. `strata` moved three rows for each pixel: a mouse's usual notch
  of 100 to 120 pixels in Chrome is 300 rows. `every-moment` multiplied its distance by `exp(12)`, 160,000, at such a notch, and stopped at its limit.
- `enya` moves one entry for each record, whatever it says: a touchpad sends many small ones for one stroke.
- Pages are treated as lines by all of these but `imgui`.

**Where.** `demos/tina/tina/windows.mojo:23` (the unit's comment, the only word on it for a Mojo program), `host/input/dolly-input-0.wat:48`; readers: `demos/enya/enya.mojo` (`type == SCROLL`),
`demos/whitney/imgui/imgui_impl_whitney.cpp:152`, `swarm/sweep`'s `sweep.mojo`.

**What it would unlock.** The wheel and the touchpad feel alike in every program, in Chrome (pixels) and Firefox (lines or pixels).

**Ways to do it**
1. `Record.lines() -> Float64` in tina beside `scale()`: down positive, 40 pixels a line, a page as the window's height is not known there: 20 lines. A package, no seed, no contract; `enya` adds up what is
   less than a line.
2. The page sends lines only. That changes `input@0` and loses a touchpad's exact pixels, which adele wants.

The first is enough.

**How to know it's done.** A test posts the same stroke as one record of 3 lines, one of 120 pixels and forty of 3 pixels: enya's selection ends at the same entry each time.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
