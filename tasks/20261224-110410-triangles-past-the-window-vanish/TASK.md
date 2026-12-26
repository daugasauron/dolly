# A triangle that reaches far past the window is drawn wrong or not at all

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: audit,bug,mojo,aretha,whitney,parked

## State
Found by running, 24 December 2026, at main 53bd3e93a; the same on round/0.1.12. Nothing is changed. Shown natively on the CPU path; the kernel is the same code on the GPU, which was not run.

## The finding
A sheet of two white triangles over the whole window, zoomed about its middle, should stay white at every zoom of 1 and more. Points lit of 400 looked at, drawn through `whitney.h`:

| Window | right up to | first wrong |
| --- | --- | --- |
| 2560 x 1440 | zoom 2.2 | 3.4: 0 of 400 |
| 1280 x 800 | zoom 5.1 | 7.6: 0 of 400 |
| 390 x 844 | zoom 7.6 | 11.4: 0 of 400 |

Past that it is not steadily gone: some zooms are right again, others light a part. The same sheet as an image (`whitney_blit`) is right at all of them, to zoom 438.

Cause: `demos/tina/tina/triangles.mojo:91-95` multiplies two lengths in eighths of a pixel in 32 bits (`_edge`), so it overflows once width times height of the triangle's bounds passes 2^25 pixels, about 5,800 by 5,800, and so does `area`.
The head of that file says "exact in 32 bits for triangles up to 2048 pixels across". `whitney.h:70-74`, which C programs read, says nothing, nor does aretha's README; nothing refuses or cuts such a triangle.

Who meets it: a plot, a map or a drawing that zooms, a wide thick line, a background larger than the window. Our own programs draw triangles of a user interface's size, so none has.
Within the limit there is no fault: 940 random runs of 40 frames each (triangles, fills, images, masks, clips turned round or outside, screens from 1 x 1) gave no difference from the plain sum, and textured triangles took a neighbouring point in 3 of 439,000 pixels.

## Ways to reconcile
Recommended: where the triangle is set up (`Triangle.of` and the compositor's draw, on the CPU, where 64-bit integers exist), cut one whose bounds pass the limit to the screen and a margin, into two to five triangles with their colours and points interpolated. The kernel stays as it is. Touches tina and aretha; rebuilds whitney and what links it, no core.
- The edges in floating point: simpler, but two triangles that share an edge may then draw a pixel twice or not at all.
- Only write the limit into `whitney.h` and return an error: honest, and every program that zooms then writes the cutting itself.

## Done when
`work/swarm/audit/scratch-A5/show/reach.c` (sh build.sh, then `run.sh reach 2560 1440 2048`) prints 400 for triangles at every zoom, and a test in `demos/aretha/test/triangles.mojo` draws one triangle 10,000 pixels across.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
