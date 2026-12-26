# Furor

An office where everything breaks where it is struck, its walls and its running programs too, moved by Box3D and drawn on `gpu@0`.

- `furor`: the office; `man furor` tells its use.
- `babel-build`: the program, compiled with Box3D 0.1.0.

The two machines are processes and their cables pipes (`machines.h`): `flight | amber`, onto a wall.

`furor` runs Box3D on one thread: over six crashes of two pianos (load about 55) every second took 18 to 35 % longer with two threads,
though natively two save about a fifth. While more than 600 pieces fall, one step does two sixtieths of a second, since contacts are found
once a step: the worst second then takes 10.8 ms a sixtieth, against 16.7 (load about 70, one thread).

## How the office breaks

Everything is convex cells bonded together. A blow cuts the cells it meets there and then: glass in a star from the point hit, wood along
its grain, the rest in lumps; what no bond holds any more is a body of Box3D's. Each step is kept, so the film and the way back are the same
steps. Its default category is every bit, so a shape that should pass through others names its own.

## Sources

`emmintrin.h` gives Box3D's SSE2 code WebAssembly's vectors, and `patience.h` lets its waiting threads sleep. Box3D itself is
upstream's, unchanged but for the call that waits (`Makefile`).
