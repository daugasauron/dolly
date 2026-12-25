# machine

- `machine`: a command typed there is shown from inside: calls, files, memory.
- `machine-build`: the program that shows it, built.
- `machine-tape`: `taped`, which writes a program anew so that it tapes its calls of the kernel.

`tape.wasm` is built from `tape.c` with Zig 0.16.0:
`zig cc -target wasm64-freestanding -mcpu=generic+atomics+mutable_globals+sign_ext -O2 -ffreestanding -fno-builtin -nostdlib -c tape.c`, then
`zig wasm-ld tape.o -o tape.wasm -mwasm64 --no-entry --export=taped --strip-debug -z stack-size=65536 --global-base=1024`.
