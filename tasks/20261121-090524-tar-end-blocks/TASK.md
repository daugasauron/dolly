# tar -cf - writes no end-of-archive blocks, and Dolly's tar -xf fails at the end of such an archive

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: bug,tar,seed,0.1.9

Reported by the Donna session (2026-11-21), building Donna inside Dolly with `rust-tools` and
`gtk-build`: an archive of 43 `.a` files from gtk-build made by `tar -cf -`, piped through gzip, does
not end in the two zero blocks of the tar format, and Dolly's `tar -xf -` then fails at its end with
`read header LASTFILE: I/O error`. Donna's build appends the blocks itself.

Two programs are involved: archives are created by sbase's `tar` (`system-tools`), and extracted by
Dolly's own `programs/commands/tar.c` (extract only, in the seed).

## Done when

`tar -cf -` ends its archive with two zero blocks, and Dolly's `tar -xf` ends cleanly at the end of
an archive whose end blocks are missing (as GNU tar does), each proved by a test that failed before.

## Closed (2026-11-25)

Round 019d passed on `integrate/0.1.9` `9f9653aec` (`scripts/round.sh verdict` in `work/integrate-018`: seed, images, the compiler's fixed point, lint, the suites in Chromium and Firefox with every demo, and the GPU stage), merged into main at `f905fd570`, tag `checkpoint-2026-11-25`. Folded into `20261121-070441-seed-019`; its tests passed in the round's suites.
