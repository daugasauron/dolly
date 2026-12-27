# Pages in a browser without WebGPU (R5, 26 December)

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: page,gpu,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

### The wish, for the next version

Dolly's own notice about a missing WebGPU ("No GPU: This browser did not provide a GPU adapter · How to enable WebGPU") stays until the visitor
closes it. Today it fades after about 10 s, and over a demo that ended it leaves a bare shell (27 of the pages below). One place:
`indicate()` in `host/gpu/gpu.mjs`, which already gives the notice a way to be put away.

### How it was seen

The addresses linked on 9100, each opened once in Chrome started without WebGPU, about 20 s, PC's shape: 98 of 99. The tower (9438/babel) was
not served any more when its turn came; it is linked on 9495 now and not seen without WebGPU. Pictures and words: `scratch-r5/nogpu/` (`rows.jsonl`, `NUMBER-PORT-NAME.jpg`). No other browser, no phone's shape. These are the demos' own
servers, not the packaged site.

### This version's front page (round/last-page 98584e3f8, read, not opened)

A card with `data-needs-webgpu` opens its picture, a sentence and a way back; nothing of the demo is fetched. Marked: dominoes, gorge, windfield,
machine, furor, forest, shakira, rise, world, gravity. A new card that needs WebGPU needs only that mark.

| Demo, on its own port | What one sees |
| --- | --- |
| dominoes 9319, gorge 9431 | a short line, then a bare shell |
| windfield 9412, furor 9438, world 9453, gravity 9453 | raw words or an empty page |
| rise 9442 | plain words, no picture |
| shakira 9433 (old copy) | a picture, then "memory access out of bounds" in the console |
| 9436 (machine) | waits and says nothing |
| forest | not seen |
| every-byte-land 9430, not marked | runs, coarser |
| deep hedger 9445 (two pages), not marked | runs |
| bell 9467, not marked | its picture, and plain words for what is missing |
| creature 9244 (old copy), not marked | the clay stands without a card; what WALK does then is not seen |
| front page 9425, desktop 9434 and 9437 | run |

### The others on 9100

| What one sees | Which |
| --- | --- |
| a short line ("NAME: this needs WebGPU: No such device"), then a bare shell: 27 | onedrawing, nameinstone, doesitfly, kintsugi, pons, thunder, bells, footstep, anygear, singingplate, sing-glass, still-life, obsidio, glasslight, grown, shatter, marbles, pour, horn, turris, castra, sand-figures, murus, arx, cado, chimes, glass-harp |
| its picture, then "This image has ended ... status 126" | marbled-paper, stained-glass, gingerbread-house |
| raw errors | the first universes 9440 |
| an empty black window | compile |
| waits and says nothing | the lantern 9435 |
| only a terminal | light |
| still loading after 18 s | glass (1345 MiB) |
| plain words, no picture | snow globe, paper-world, shadow-stage, universe 3 |
| a still picture | Every line 9441 |
| run, drawn by the processor | the rest, all of the last ten among them (school, one thread, crossword, paper desk, bell foundry, sweep, shadow theatre, paper village, pop-up card, paper star), some coarser (candle-pyramid) |

### Before anybody takes up the wish (R3)

The note of this version (`b47952040`) goes away after ten seconds or at the first press on purpose: it may not cover a program's buttons (adele lost a
click that way). So: stay only while no program has drawn, or stand where it covers nothing.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
