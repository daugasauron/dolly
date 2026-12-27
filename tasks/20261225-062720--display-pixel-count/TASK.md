# display@0 bounds a frame by each side, not by its number of pixels

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: display,core,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**First, the trap.** `host/display/kernel.c` (`display_set_size_packet`) checks `(uint64_t)width * height * 4 > capacity`. Without the checks of
each side, 2^31 by 2^31 wraps to 0 in 64 bits and is admitted. The new check compares `(uint64_t)width * height` with the number of pixels, without the 4.
The stride (`width * 4` in 32 bits) wraps from a width of 2^30 on, which the same check then refuses.

Found by R5, 25 December, by reading, at round/speed; nothing tried. For the next round (the coordinator, 06:18): it changes a second contract.

**Who is hit.** A program that draws through display@0 on an upright phone at scale 3: the resize event names 1170 x 2532, and the kernel refuses more
than 2304 rows (EINVAL). The two buffers hold 4096 x 2304 pixels each, so there is room. GPU programs are free of it with R1's change (`9e7b72785`,
a frame's pixels bounded, not its sides). The finding with its measurements: `tasks/20261224-141413-resize-above-the-largest-frame`.

**Where the bound stands**
- `host/display/dolly-display-0.wat`: `DOLLY_DISPLAY_MAX_WIDTH`, `_MAX_HEIGHT`. One number of pixels instead; the contract's digest changes.
- `host/display/kernel.c`, `display_set_size_packet`: the trap above.
- `host/display/client.c`, `decode_display_surface`: each side, then stride times height.
- `host/display/display.mjs`, `paint` (trusted side): each side, then `stride * height` against the buffer. JavaScript's numbers do not wrap here
  (32-bit words, below 2^53 after the stride's own check), but keep the comparison with the buffer's size: the page reads that many bytes.
- `programs/ghostty/display.c`, `set_layout`: cuts each side off. A 5K canvas then needs one factor for both sides and the scale, or its shape changes.
- `demos/blender/ghost/GHOST_SystemDolly.cc`: the same cut. `test/display-transport.test.mjs`: tests a refusal of each side.

**What it rebuilds:** the kernel, libdisplay and what links it, the terminal.

**The resize event** (`host/input/input.mjs`, `pushSurface`, page side alone): right for every phone. A canvas above 9.4 million pixels (5K) is told a
size that no frame can have; one factor for both sides and the scale mends it, a few lines.

**Done when** a program that takes the event's size as it comes draws through display@0 at 390 x 844 and scale 3 in both browsers, and
the kernel refuses 2^31 x 2^31, 2^30 x 1 and one pixel more than the count.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
