# Every byte

The computer the page runs, seen from inside. The ground is every file, byte by byte; a program that runs is its own file, stood up; beams are what its calls carry.

- `every-byte`: the page.
- `every-byte-build`: the program that shows it, and `banner`, whose letters one pulls while it runs.
- `every-byte-tape`: `taped`, which writes a program anew so that it tapes its calls of the kernel.

`taped` puts `tape.c` or `glass.c` into a program, each a module with its own memory. `every-byte-tape` builds both with the clang and lld of [Zig](../zig/README.md), built inside Dolly.
