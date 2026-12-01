# The compiler's fixed point once per release, not in every development round

- STATUS: OPEN
- PRIORITY: 230
- TAGS: iteration,seed

Step 3 of `20261201-093700-growth-01` (approved by the owner, 1 December). `scripts/round.sh`'s
`compiler` stage rebuilds the seed compilers (C, Rust, Go) inside Dolly and, when their bytes
differ from the pins, pins them and fails: another full round follows. Any libc change changes
the compiler's bytes (the libc is linked into it), so every libc fix costs two full rounds. In
0.1.9 all five seed changes did.

## Question to measure first

Does a compiler that differs only in the libc linked into it compile the same bytes? Take the two
seed compilers on either side of a 0.1.9 seed round (`config/source-pins.sh` history), compile one
corpus (a C program set and a C++ one) with each in a session, compare the outputs.

## Done when

If the outputs are identical: development rounds build with the pinned compilers, and the
fixed point runs once, at release (`scripts/round.sh`, `docs/development.md`). If not: the cause
is recorded and the task says what would make it so.

## State, 1 December 2026

Not started; tonight's focus is arch-06.
