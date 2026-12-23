# A fill in a translucent colour is drawn solid, and eight programs of one night counted on it to blend

- STATUS: OPEN
- PRIORITY: 220
- TAGS: audit,bug,whitney,aretha

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Not run. Nothing is changed.

## The finding
`demos/aretha/aretha/compose.mojo:138-145`: a FILL stores its colour over the lanes it covers. `replaces` (alpha 255) only decides whether the screen is read first, to keep the lanes outside the fill; the
colour under the fill is never mixed in. Masks (text), images with alpha and triangles do blend, in the branches below it.

What a program's author reads says otherwise, or nothing: `demos/whitney/whitney.h:3` "straight alpha in the high one", `:66` nothing about fills; `demos/aretha/aretha/draws.mojo:23` "opaque where its alpha is 255", and
`opaque()` (:102) already treats a translucent fill as one that lets through what is under it. GPUI's port found out and draws a translucent fill as two triangles.

Programs that asked for a translucent fill and get a solid one:
- `swarm/apart`: `demos/light/light.c:409` (0xb0262626, and :430, :445), `demos/talk/talk.c:256`, `demos/live/lens.c:212` (0xe0262626);
- the `swarm/mojo-app-*` branches, `SHADE = 0xD8120F0D` behind their words: `strata.mojo:335,343,366`, `every-moment.mojo:404,408,436,444,460`, `time-block.mojo:277,304,715`, every-byte's `scene.mojo:251,268,272,277`, `tunnel.mojo:479,500,505`.

Mostly it looks like a darker box than meant. In `light.c` a bar in the accent at a quarter of its strength comes out in the full accent, under words in the accent. On main every fill has alpha 255, so nobody saw it.

## Ways to reconcile
Recommended: a FILL whose alpha is not 255 blends as a triangle's colour does: one branch in `compose.mojo`, and one case more in `demos/aretha/test/operations.mojo`. Nothing on main changes its look. It rebuilds aretha, whitney and what links them, no core.
Or: say in `whitney.h` and `draws.mojo` that a fill replaces. Every author will still try it.

## Done when
A half-transparent fill over a known colour reads back as the mix, on the CPU and on `gpu@0`.
