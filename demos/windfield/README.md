# windfield

A field of cut paper at the end of a day; a line drawn over it is the wind. Ten mills stand along a path: once the wind
has woken them all, the cranes come down.

- `windfield`: opens the field on the whole page.
- `windfield-build`: the program, one Mojo source for its kernels, its shaders and itself.

[`field.mojo`](field.mojo) is what the graphics card runs: kernels that choose the strips in view, carry the wind and the
scraps, and the functions of each corner and pixel (`tina.draw`). [`windfield.mojo`](windfield.mojo) is the program:
passes (`tina.passes`), the eye, the hand.
It draws fewer pixels where that makes a slow card faster (`Detail`).

[`test/windfield-browser.mjs`](test/windfield-browser.mjs) opens it at a desktop's and a phone's size and
checks that the wind is where a stroke was drawn, which `windfield FILE` notes in FILE.
