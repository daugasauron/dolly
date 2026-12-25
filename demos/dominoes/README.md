# dominoes

A hall at evening with 6,952 stones on its floor. One is pushed, and for 69 seconds the rest follows: a double spiral, a
line beneath a bridge, nine lanes of a rainbow, stairs, a ball in its run, a field of 4,500 that shows a picture once it
lies, books, a pendulum and a tower, matches, candles, a thread that burns through, a bell. Box3D moves all of it on
Dolly's side; nothing is told when to move. Where a stone stands wrong the chain ends, and a touch sends it on.

"One that types" is a second chain. Its stones carry letters: as they fall they type `date +%H:%M` on a screen, the shell
runs it, and the field behind shows what it said. The exit status lets go one of two balls, each before
a way of its own. "Type another" takes any command, and so does `dominoes -c COMMAND` (40 letters at most); one that takes longer than ten seconds
is ended. In a chain of one's own, "A command" does the same, with room for five letters of the answer.

At the end of a chain "Your name in stones" takes up to twelve letters, as many of the world's as the type has, and lets them
fall in a field; `dominoes -n NAME` does it at once. In a window held upright, names and answers stand in two lines or three.

- `dominoes-build`: `dominoes`, a chain of falling stones, built.
- `dominoes`: draw a line, stones stand along it; push one, and a minute follows.

One's own chain is kept in `~/chain`; "Save it" hands it out through the page, "Open one" takes one in. It is a text: one thing a line, each on from where the last one ended.

```
line -70,20 -50,20
word Dolly
candles
bell
```

`dominoes FILE` opens such a text, `dominoes -t FILE` tries it without a picture: where each thing ends, whether all falls,
and else where it stops; its status is 0 only if all falls. `dominoes -r FILE` pushes it before one's eyes and leaves once it lies, with the same status. `dominoes -l FILE` lists what was touched, when, and where it lies. The things: `line x,z x,z ...`, `loop x,z ...`, `word TEXT`,
`run COMMAND` (the chain goes on if it ends well), `answer 5` (a field for so many letters of what the last command said), `spiral`, `rainbow`, `ball`, `books`, `tower`, `candles`, `picture`, `bell`. The floor goes from -90,-60 to 90,60.

`chain.h` is the physics, `plan.h` the text, `course.h` the pen and the devices, `evening.h` the prepared chain, `film.h` the camera,
`room.wgsl` the picture. A stone that lies becomes part of the floor, so only the front costs time. "Will it run?" builds
the same chain a second time and steps it without a picture, on a thread of its own; it runs the chain's commands too.

Sound is `struck.c` (demos/struck). `emmintrin.h` and `patience.h` are babel's (demos/babel): Box3D's SSE2 on WebAssembly's vectors.
