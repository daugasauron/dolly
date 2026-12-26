# Every byte and "Dolly from the inside" become one demo

- STATUS: OPEN
- PRIORITY: 330
- TAGS: release,demos

## The owner's words, 26 December 2026

> "every byte of this computer" - I don't like the fish thing the other stuff is ok. [...] I still don't like "Dolly from the inside", bake it together with the "every byte of this computer" and make the graphics simpler? Similar to the git compile thing with some beams.

## State, 26 December 2026

Not begun. First in charge: 07.

- The aquarium with the fish goes.
- `machine` as a demo of its own goes; what it shows (programs, the kernel, what passes between them) moves into Every byte.
- The graphics get simpler: the language of `rise` (Git being compiled), with beams for what passes between the parts.
- From the finger to the changed picture took 0.4 to 0.5 s on 26 December: something answers within 50 ms.

## Done when

One card on the landing page; no fish; no machine card; played in Chrome, Firefox and at phone size.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.

16:15, agent 07: after `cc`, a.out sometimes gets no lot in Firefox. Cause: Firefox's clock steps by 0.02 ms, so the last write and the
close can carry the same time, and the sort in the demo's story.mojo may swap them. Seven Firefox recordings replayed 100 times each: the
three with equal times lost the lot in 50 to 76 of 100, the other four never; with a sort that keeps the order none did. Pressing `cc` in
the browser test did not catch it (10 of 10 passed on the old images), so the test also replays 20 files with equal times. Still to come:
that test red ten times on the old images, then on the mended ones ten times in Firefox and five in Chrome.
