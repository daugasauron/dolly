# What configuring inside Dolly found in the core: six gaps, none blocking a recipe

- STATUS: OPEN
- PRIORITY: 140
- TAGS: libc,toolchain,commands,arch-06

Found by `pkg-04` (3 December 2026), running Autoconf and gnulib checks of zsh, libffi, OCaml,
Emacs and CPython inside Dolly on round 1's images (details and logs: that task's 13:40 section,
`work/pkg04-scratch/`). Each recipe works around its case today.

1. The libc exports `prctl` and `getauxval` but installs neither `<sys/prctl.h>` nor
   `<sys/auxv.h>`: a configure's link test finds them, the compile then fails (zsh and OCaml
   state them unavailable). Either the headers with the functions' Dolly behaviour, or neither.
2. `cc` refuses `-S` (assembly output) and `-print-search-dirs`; libffi's build asks for the first.
3. sbase `grep` ends a line at a NUL byte, so a match after one is missed.
4. `futimens(AT_FDCWD, NULL)` does not fail with `EBADF`, and the change time it leaves is older
   than the access time it set (gnulib's `futimens` test).
5. `nanosleep` mishandles large arguments (gnulib's test; which values, not yet read).
6. `cc -s` with `--dolly-cast-emulation` fails in wasm-opt; zsh's configure adds `-s` unless
   `LDFLAGS` is set.

Done when each is fixed or recorded as Dolly's answer, with a case that holds it.
