# The memory budget counts a threaded program's first size, not what it uses

- STATUS: OPEN
- PRIORITY: 50
- TAGS: core

The page admits a spawn while the programs' memory stays under 4 GiB (`page/process-supervisor.mjs` `#spawnWait`,
`processMemoryBudgetBytes`). A program without threads counts what it uses, its heap's break, at each call. One with threads counts
the size its memory starts with: 281 MB for one that uses about 4.4 MB (measured in Chrome on 25 December 2026, by the round's
hardware part). By calculation about 15 of them fill the budget on paper, and a sixteenth beside its siblings waits.

The change itself is one line: `#syscall` sets `process.memoryBytes` for these too; the number is already sent and shown in
`/proc/memory`. Why it is not made with that line alone: a threaded program's memory is shared and takes its whole ceiling at once,
and Chrome commits under 32 GiB of such memories a page (`page/process-worker.mjs` `processMemory`). Past that the ceiling is halved
until it fits, so more programs admitted are programs with less memory each, and one that needs it meets ENOMEM midway. Today's
count hides that by admitting few.

Done when: 40 threaded programs started at once (`xargs -P 40`), each using 50 MB, all end well in Chrome and Firefox, and a build
whose threaded children need 1 GiB each still ends well at `-j16`; the budget then counts use, and what the ceilings take of the
browser's commit is a second sum beside it.
