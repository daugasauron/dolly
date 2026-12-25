# gravity

A city made of the source of [Box3D](https://github.com/erincatto/box3d), the physics engine that holds it up. Each brick bears 48 lines.
Change one: it is compiled in the tab, the engine starts again with every brick as it was, and the city answers.

- `gravity`: the city, with the compiler.
- `gravity-build`: the program, the sources and the engine built of them, as a package.

How it goes: `city.c` is a program over Box3D that steps the bricks and writes where they are to its standard output. `gravity.c` keeps the
files, starts the compiler (`make`, only what changed) and the engine, and hands over from one to the next; `ui.c` is the text, the hands
and the eye. `stone.mojo` finds the picture: rays through a tree about the bricks, the sun with soft shadows, light off other things,
kept over pictures and smoothed. An engine that crashes is a process that ends: the city stands still until the line is mended.
To say where it fell, `make witness` compiles what changed once more, with a mark at the start and end of each function, and that program
is run from where the engine stood. It is six times slower, so only an engine that fell is asked. `sound.c` makes the knocks, from how
suddenly the bricks' speeds change.

The lit lines are the functions that ran in the last step: `functions.c` puts a flag into a copy of each file as it is compiled (`ran.h`),
and the engine sends the flags with the bricks. Functions in headers aren't counted. The district to the left is Box3D's own tests
(`engine.sh` runs them after each change): green where one passes, red where not.

`gravity /usr/src/gravity /usr/src/gravity/build` opens it; the changed files stay changed there.
