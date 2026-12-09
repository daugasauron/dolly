# Does an image's identity need the seed, or only the contracts it runs on? Measure, then the owner

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: iteration,seed,architecture

Step 4 of `20261201-093700-growth-01`. The image build ID (`scripts/write-build-id.mjs:9-13`)
hashes the seed (`dolly.data`), the process contracts and the kernel-plugin and image contracts;
the page refuses any image, session, custom image or offline pack stamped with another ID. So a
libc fix makes every image stale. Programs carry their libc linked in and depend at run time on
the process contract, unchanged since v0.1.5. If the identity covered only what an image runs on,
a libc fix would rebuild only the images that need it, and a release would still rebuild all.

On 1 December the owner kept one identity for the module contracts (the integrator's
recommendation; `sockets@0` and `pty@0` into `runtime@0`, task `20261201-093700-arch-05`). This
task is the other half: the seed. It reopens the owner's rule of 2026-10-13 ("complete rebuilds
... robust and reliable"), so it is a proposal with measurements, not a change.

## What to measure

What in `dolly.data` an image depends on when it runs (versus when it is built); whether recipe
pins carry the seed (`scripts/update-recipe-pins.mjs`); what a mixed catalog would break
(sessions, offline packs, packages built in one image and installed in another).

## State, 1 December 2026

Not started. arch-06 (a libc of Dolly's own) changes what the seed is; measure after its design.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. A question for the owner that the work has not needed since.
