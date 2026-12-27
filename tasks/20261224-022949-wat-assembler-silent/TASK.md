# Dolly's own WAT assembler drops `offset=` without a word, and hangs on a misspelt local

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,build,abi,toolchain,small,parked

## State
Proven by running `assemble` of `scripts/wat.mjs` on small texts, 24 December 2026, at main e65e5edec
(`work/swarm/audit/scratch-A3/wat-probe.mjs`). No contract or fixture in the tree uses any of these forms today, so nothing built is wrong.

## The finding
`scripts/wat.mjs` assembles every contract since 15 December, a subset of the format, and its header lists that subset. An unknown instruction
or module field stops it with a message. These do not:

| Text | Result |
|---|---|
| `(i32.load offset=8 (i32.const 0))` | a valid module that loads from 0: the same bytes as without `offset=8` |
| `(local.get $b)`, where no `$b` exists | never ends: `indexOf` gives -1, and `unsigned(-1)` shifts it for ever |
| `(memory 0x10)`, `(memory 1_000)` | a module without a size, refused later by whoever compiles it |
| `(param i23)` | type byte 0, refused later too |

The first is the one that counts: an author of a fixture or a contract writes a common form, gets a valid module, and it does something else.
In `folded` an instruction's first operand is taken as its immediate, and for loads and stores nobody reads it.

`generate-abi-constants.mjs` has a gap of the same kind: it takes a contract's constants by a pattern of decimal digits. One written in hexadecimal is left out
of the C header and of `abi.mjs`, silently, though `wat.mjs` reads it well.

## Ways to reconcile
Recommended: refuse. A load or store with an operand that is not a list, a name `resolve` or `local` does not find, a limit that is not decimal
and a type not in `valueTypes` throw, as an unknown instruction does. Five lines, and the bytes of today's contracts stay as they are, so it rebuilds nothing. In
`generate-abi-constants.mjs` an exported `DOLLY_` global that the pattern does not take throws.

## Done when
Each row of the table is an error with the name in it, and `npm run build:runtime` writes the same contracts as before.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
