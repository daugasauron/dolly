# Every byte

The computer the page runs, seen from inside. The ground is every file, byte by byte; a program that runs is its own file, stood up; beams are what its calls carry.

- `every-byte`: the page.
- `every-byte-build`: the program that shows it, and `banner`, whose letters one pulls while it runs.
- `every-byte-tape`: `taped`, which writes a program anew so that it tapes its calls of the kernel.

`tape.wasm` is built from `tape.c`, and `glass.wasm` from `glass.c`, with Zig 0.16.0:
`zig cc -target wasm64-freestanding -mcpu=generic+atomics+mutable_globals+sign_ext -O2 -ffreestanding -fno-builtin -nostdlib -c tape.c`, then
`zig wasm-ld tape.o -o tape.wasm -mwasm64 --no-entry --export=taped --strip-debug -z stack-size=65536 --global-base=1024`.
