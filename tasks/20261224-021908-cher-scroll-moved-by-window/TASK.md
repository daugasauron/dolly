# cher moves a wheel record by the window's position, so scrolling is wrong everywhere but at the top left

- STATUS: OPEN
- PRIORITY: 260
- TAGS: audit,cher,bug,controls

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
A SCROLL record's x and y are how far the wheel went, in thousandths of its unit (`host/input/input.h:28`, `host/aretha/aretha.h:64`), not a place.
cher's `Desk.route` hands it to `Desk.forward` (`demos/cher/desk.mojo:1037-1040`), and `forward` takes the window's x and y off it, as for a
pointer (`desk.mojo:845-849`). On round/0.1.12 the same (`desk.mojo:1148`, `:1355-1358`).

By the code, for a window whose content starts at (960, 600):
- A touchpad's 1 pixel down (y 1000) arrives as 400; under a window at y 1200 it arrives as -200, up.
- input@0 leaves x at 0 (`host/input/input.mjs:203-206`), so every wheel record says "960 thousandths left": about one pixel a record, one
  whole line where the browser counts in lines (40 pixels in Ladybird), one whole page where it counts in pages.
- A mouse's notch of 100 pixels is only 0.6 % off in y, which is why nobody saw it.

Who takes the false x: Ladybird (`demos/ladybird/ui/WebContentView.cpp:263`), ImGui on whitney (`imgui_impl_whitney.cpp`, case 7), GPUI
(`demos/gpui/gpui-whitney/src/event.rs`, SCROLL). Those that read y alone (SDL, the Mojo terminal, the landing) get the false y.
`nest` routes through the same Desk; `solo` copies the record unchanged and is right.
`demos/cher/test/cher-desk.mojo` never sends a SCROLL.

Two smaller things of the same record:
- It goes to the focused window, not to the one under the pointer (`desk.mojo:1038`), while its own page and every desktop scroll what is pointed at.
- aretha.h promises an x that input@0 never fills: the page posts `deltaY` alone (`input.mjs`, the wheel listener), so sideways scrolling exists
  nowhere in Dolly.

## Ways to reconcile
1. Recommended: send the SCROLL with `self.send(id, record)` in `route`, to the window under the pointer, else the focused one; one case in
   `cher-desk.mojo` with a window off the origin. Rebuilds cher's images only.
2. With it, or in the next page change: post `deltaX` too and fill x. Page side; input.h's comment gains the x (the seed, so it waits for a round).

## Done when
`cher-desk.mojo` routes a SCROLL of (0, 1000) to a window at (960, 600) and reads back (0, 1000).
