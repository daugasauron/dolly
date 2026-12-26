# gravity

A city made of the source of [Box3D](https://github.com/erincatto/box3d), the physics engine that holds it up. Each brick bears 48 lines.
Its button turns gravity: one line of the engine changes, the engine is compiled in the tab, and the city rises. Turned back, it falls,
and once it lies still it goes back the way it came and stands again.

- `gravity`: the city, with the compiler.
- `gravity-build`: the program, the sources and the engine built of them, as a package.

How it goes: `city.c` is a program over Box3D that steps the bricks and writes where they are to its standard output. `gravity.c` keeps the
files, starts the compiler (`make`, only what changed) and the engine, and hands over from one to the next; `ui.c` is the eye, the hands
and the button. `stone.mojo` finds the picture: rays through a tree about the bricks, the sun with soft shadows, light off other things,
kept over pictures and smoothed; `demos/world` draws with it too. `sound.c` makes the knocks, from how suddenly the bricks' speeds change.

The lit lines are the functions that ran in the last step: `functions.c` puts a flag into a copy of each file as it is compiled (`ran.h`),
and the engine sends the flags with the bricks. Functions in headers aren't counted.

`gravity /usr/src/gravity /usr/src/gravity/build` opens it.
