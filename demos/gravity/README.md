# gravity

A city made of the source of [Box3D](https://github.com/erincatto/box3d), the physics engine that holds it up. Each brick bears 48 lines.
A click opens the code of the wall under the pointer; Space shoots a ball there (on a phone a tap, and a finger held). What it strikes falls apart into lines of its own source, which lie in the streets, each
of them to be opened too; after a few quiet seconds they fly back, and the bricks type themselves up again.

- `gravity`: the city.
- `gravity-build`: the program, the sources and the engine built of them, as a package.

How it goes: `city.c` is a program over Box3D that steps the bodies, is told of new ones over its standard input and writes where they all
are to its standard output. `gravity.c` keeps the files, breaks bricks and puts them together again; `ui.c` is the eye and the hands. While
the pieces are seen to fly home, the engine has long been told how the city stands (`heal`). `stone.mojo` finds the picture: rays through a
tree about the bodies, the sun with soft shadows, light off other things, kept over pictures and smoothed; `demos/world` draws with it too.
`sound.c` makes the knocks, from how suddenly the speeds change.

The lit lines are the functions that ran in the last step: `functions.c` puts a flag into a copy of each file as it is compiled (`ran.h`),
and the engine sends the flags with the bricks. Functions in headers aren't counted.

`gravity /usr/src/gravity /usr/src/gravity/build` opens it.
