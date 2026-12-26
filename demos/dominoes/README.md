# dominoes

A hall at evening with 6,952 stones on its floor. One is pushed, and for 69 seconds the rest follows: a double spiral, a
line beneath a bridge, nine lanes of a rainbow, stairs, a ball in its run, a field of 4,500 that shows a picture once it
lies, books, a pendulum and a tower, matches, candles, a thread that burns through, a bell. Box3D moves all of it on
Dolly's side; nothing is told when to move.

- `dominoes-build`: `dominoes`, the program.
- `dominoes`: the hall at once.

| | Mouse and keys | Fingers |
|---|---|---|
| Move | W A S D or the arrows, Shift faster | two fingers draw the floor along |
| Look | right button held | two fingers turn |
| Nearer, farther | wheel | two fingers apart, together |
| Set a stone, a row | click, draw | tap, draw |
| Push a stone | click it | tap it |
| All up again | R | Begin again |

Until one moves, the eye follows what falls. "Begin again" sets one's own stones up too; pressed while nothing has fallen, it
takes them away. Above the floor one goes faster, the higher the faster.

`chain.h` is the physics, `course.h` the pen and the devices, `evening.h` the prepared chain, `film.h` the eye that follows,
`main.cpp` the hand, the walk and the picture, `room.wgsl` its shaders. A stone that lies becomes part of the floor, so only
the front costs time.

Sound is `struck.c` (demos/struck). `emmintrin.h` and `patience.h` are babel's (demos/babel): Box3D's SSE2 on WebAssembly's vectors.
