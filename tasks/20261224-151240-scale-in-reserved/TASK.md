# The resize event carries the screen's scale, and the header calls the word "reserved"

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: input,phone,contracts,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Buttons 44 points high on every screen. A program knows its size in device pixels only; to know a point it needs the scale. The page sends it, but nobody writing against `input.h` can know that.

**Read in the source** (24 December, main at 7dee559c7)
- `host/input/input.mjs`, `pushSurface`: the record of a `SURFACE` event has `first: scale * 1000`, between 500 and 4000.
- `host/input/input.h`: that word is `reserved[2]`'s first. The paragraph on `SURFACE` names x and y, and nothing else; it speaks of "the device's scale" only to explain them.
- The contact of a touch goes the same way: `demos/tina/test/bindings.mojo` checks "The contact, input@0's reserved[0]".

**Who relies on it.** The seven stone games (`swarm/babel`) for their buttons' height, found by reading the page's source; tina for a touch's contact. A program that trusts the header takes "reserved" for zero, and draws a button of 15 points on a phone.

**What it would unlock.** Text and buttons of the right size on a phone, for programs in C without tina.

**Ways to do it.**
1. Name it in the header's text: `SURFACE  reserved[0]: the device's scale in thousandths`, and the contact likewise. No byte moves, nothing breaks. But `input.h` is included by programs, so see what the text alone rebuilds, and let it ride in a batch.
2. Give the words names (`uint32_t first, second`, as the page's writer calls the first), keeping the layout. Clearer; every use of `reserved[0]` changes with it.

The first with the next batch that touches `input.h`.

**How to know it's done.** The header says where the scale is, the WAT's description agrees, and a test reads 3000 from a page at scale 3.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
