# A package request that has ended keeps the line until all of its packs are down, and until then amy has no number

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: packages,amy,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What a person sees.** In the house a picture is pressed, and its program does not begin to come for up to 16 s, because another one was on
its way. The same in cher's finder: an install that is cancelled blocks the next one. And whatever is fetched says 0 for as long as it
downloads, then jumps.

**Measured**, 25 December, house13's first build on the PC, Chrome, a line of 50 Mbit/s, one play. The house asked for Ladybird (49 MB in seven
packs) 1.8 s after its first picture, ended that amy process about 2 s later, and started amy for the film's player. The player's first request,
its index, went out at 21.5 s, after Ladybird's last pack was in (14 s) and unpacked. Its own 6.4 MB then took 2 s. Ladybird alone, in
the other play: 0 % from 3 to 26 s, 44 % at 28 s, all there at 30 s.

**Where.** `host/packages/transport.mjs`, `answer()`: the request's end (`retire`) is raced only inside `publish`. While the packages Worker is
asked for the package or its next chunk (`await ask(...)`), nothing hears it; the Worker answers its first chunk only when all packs are
down, since they are merged in path order (`page/packaged-snapshot.mjs`, `packagedSystemSnapshot`). `finally` would end the Worker, and with it the
downloads, but is not reached.

**Wanted.**
1. `ask` raced with the request's end, as `publish` is: `Promise.race([asked, retirement.then(() => { throw … })])`. The page's side only, no
   image is rebuilt. Not tried.
2. Bytes while the packs come. The mailbox has only the size of the package and chunks of it, so this is a change of `packages@0`: a question
   of the contract, for a round that touches it anyway.

**What the house does until then.** Nothing is fetched before the eye has stayed a second, the smallest first, Ladybird last; and a picture says
"being fetched" until amy has a number.

**Done when** a test on a slowed line starts `amy install` of a large package, ends it, and the next `amy install` asks for its index within a second.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
