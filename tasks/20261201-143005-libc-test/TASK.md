# musl's libc-test inside Dolly: what today's libc passes, the new libc's acceptance list

- STATUS: OPEN
- PRIORITY: 260
- TAGS: libc,iteration

Step 2 of `20261201-093700-growth-01` and the baseline of `20261201-093700-arch-06` (Dolly's own
libc, the owner's focus from the evening of 1 December). Ports find the libc's gaps one at a time, each a
seed round (six of 0.1.9's twelve seed changes were adapter fixes). musl's own test suite,
libc-test (functional, regression, math), built and run inside a Dolly session with the image's
`cc`, finds them first and gives a table of what the libc does: the acceptance list a libc of
Dolly's own must meet.

## Done when

- libc-test pinned (a commit and its archive's SHA-256), built and run inside Dolly against
  today's libc (the served v0.1.9 has it: no `process/` change since), its per-test results in
  `work/libc-evidence/libc-test/` and summarized here: passed, failed, refused at build, with the
  failures grouped by cause.
- The run is repeatable by one command, so the new libc can be measured the same way.

## State, 1 December 2026

The integrator starts it tonight beside the arch-06 design.
