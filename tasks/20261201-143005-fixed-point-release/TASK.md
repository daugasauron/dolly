# The compiler's fixed point once per release, not in every development round

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: iteration,seed

## Closed, 5 December 2026

The outputs are identical, and the fixed point is the release round's:
- `49c429507` (in main): `docs/development.md`, "A release": between releases a round is
  `round.sh seed images`, then `round.sh lint suites`; the `compiler` stage runs at the release.
- The measure is in every round's build: `demos/llvm/Dollyfile-llvm-cc`'s `same` compiles its C
  and C++ samples with the seed's compiler and with the new one, linked with the round's libc, and
  `cmp`s the objects. Round 5, whose libc changed after its seed (`9db961ef5`, `12814fc2e`,
  `c61cf0fe6`) and whose compiler therefore differed from the seed's (`d02a63a24` repinned it),
  passed it: `[llvm-cc] CXX-OK 10 thrown`, images pass 1 "exit 0, pins hold"
  (`work/night-1201/build/round-seed5-images-1.log`, `round-seed5.log`).
The musl rounds still run the compiler stage because they change the seed's libc itself; 0.1.10's
release round is the fixed point (arch-06).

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
