# Gorge

An engine whose worlds are functions: one file says how far any place is from something solid and what it is made of,
and the graphics card makes the triangles, the light and the picture from it. Written in Rust on `gpu@0`. Nothing of a
world is downloaded.

- `canyon`: a gorge with a temple cut in its end, after the Treasury at Petra; 62 million triangles.
- `city`: a street at night in the rain, lit by nothing but its own signs, lanterns and windows; 62 million. What its wet road and its
  glass mirror is traced: a ray for every fourth pixel goes through the world's own field, and `polish.wgsl` shares what
  they met among their neighbours and the frames before. A taxi waits by the next dark lantern. With each of the four
  lanterns the night goes on: the sky turns blue, the rain lets up, stars come out, the sun rises. Trains come and go on the arches at both ends. The signs' letters are distances, made
  from Noto Sans JP Bold; the letters over the picture are Iosevka Term's, also as distances (both SIL Open Font License).
- `reef`: corals, shoals and a wreck under sixteen metres of water, the sun in moving beams, through two arches; 56 million.
- `snow`: a forest of pines at night, a frozen lake and a hut, under northern lights that move.
- `cave`: a cavern under the mountain, lit by crystals, by what lives in it and by one hole in its roof, which opens when all its lanterns burn.
- `minster`: a church of stone in the morning; the sun's light takes the colours of the glass it comes through.

- `gorge`: a canyon of 62 million triangles, made and drawn on the graphics card.
- `gorge-build`: the renderer, compiled inside Dolly by Cargo.

Each world has four to six dark lanterns. When all of them burn the world changes: the rain stops, the northern lights grow, a door opens. A bell rings from the nearest one; whoever comes near a lantern lights it. The
door of the temple opens when all of the canyon's burn, and paper lanterns rise where a world's last one was lit.
Lanterns, a door: `//@ light X Z`, `//@ door`.

Walk by W, A, S, D and the mouse. By fingers: the left thumb walks and, further out, runs, the right one looks round, a tap goes where it points, and four buttons at the top are the lamp, the hints, the next world and, tapped twice, the way out. Who lights no lantern for ten seconds is shown by a sign where the nearest dark one is. Shift runs, F is a lamp in the hand, H says the keys again. N goes to the next world, T back to the tour, Q leaves for the shell.
`[` and `]` turn the sun; the bounced light follows it.

Things are placed by lines of text, in a world's file (`//@ thing ...`) or in `~/gorge/things.txt`, which any program or
person may write: `lantern on 60 1` stands 60 metres along the way, a metre to its right (`man gorge` has the words). What
moves is written as 80 bytes a thing into `~/gorge/things`, whole or not at all; `here` tells where the eye is and `field` how
far the rock is, so that a program can let things fall on it (`src/things/gorge.h`, `throw.c`, which is there as `throw`). `processes` keeps a lantern
for each process of the machine the world runs in, and a lit sign for each file a compiler works on.

Each world has a gate into the next: an arch of the railway in the street opens on the reef, an
arch of the reef on the canyon, the temple's door on the forest, a tunnel in the ice on the
cavern, whose far end is the minster's, and that one's west door on the street. The world behind it is made while one walks, and is drawn where the gate is seen; nothing is waited
for. `//@ from` says where one comes into a world, `//@ gate WORLD` where one leaves it (`src/gate.rs`).

Whatever lies in the middle of the picture says which number put it there. Hold the mouse button on any wall, rock or house and pull it toward you, or push it away (a finger rests on it for a moment first). The card tries every
number of the world's own source, some 400 in the canyon, a little less and a little more, and finds which of them put that place there; the line is
shown with its number, and as the hand moves the number is worked out that brings the place along. The world is made
again with it for every third picture or so: a small one round the hand, the full one when it is let go. The change is written into
`~/gorge/WORLD.wgsl`. The wheel or X takes another of the numbers that move the place, Z takes the last change back. The other way round it is the same: change
nothing but numbers in that file and the world obeys without compiling (`src/laws.rs`, `src/hold.rs`, `src/wgsl/feel.wgsl`). The exponent of a `pow` stays in the source.
A number that is a constant of its own at the top of the file (`const CLIFF = 134.0; // the rock wall the temple is cut in`) is offered first, with its comment. The hand is there as soon as the
world stands at its coarsest; a press before that is kept, with how far the hand went, and answered then (`src/wish.rs`).

The worlds lie in `~/gorge`. Save one while it runs and it is made again around you; what is wrong with it is in
`~/gorge/errors`, what a frame costs in `~/gorge/numbers`. A world's file has a few `//@` lines for the engine (the water's
height, the sun, the walk, rain) and these functions:

| | |
|---|---|
| `field(p)` | metres from the nearest surface, below nothing inside it; rises by `STEEP` a metre at most |
| `kind(p, n)` | a number from 0 to 1 kept with each corner, for `matter` to tell one material from another |
| `coarse(p, slope)` | colour and glow as far light finds them: what the bounced light is made of |
| `matter(p, face, kind, wear, way, far, wide)` | what the eye sees: colour, face, roughness, glow |
| `sky(way, sun)`, `haze(p, drift)` | above, and in between |

`npm run image -- gorge` builds it. `src/still.rs` draws the same canyon natively, without a window, for comparison:
`cargo run --release -- OUT.png 2560 1440`.

A phone gets the same program with less room: a canvas narrower than 500 CSS pixels, or small limits, takes a coarser
set, about 16 million triangles in place of 73 million.
There one world is held at a time: its gate is filled with light, and the next is made when one goes through.
`GORGE_LIMITS=least gorge` does so anywhere.

Where the card has no memory left, because it is small or other programs hold it, the engine takes less, in this order:
one world at a time instead of two; a phone's triangles, light and shadows; half the picture's width and height; a world
of 16 cm triangles. If that finds no room either, it says so in the picture's place and goes on once there is some.
It does not take more again before the next start.

`gorge room`, natively, makes all six worlds with a PC's and with a phone's settings and fails if one takes more than its buffers hold. Run it after every change to a `field`.

What a stranger waits for at the first start is the card's compiler. It copies a function out at every place that calls it, so the large ones (`field`, `shaped`) are called at one place, in a loop. Uploads go before the programs, so that
all of these fit one packet and are compiled side by side.

| on the card, in MB | street | each of the other five |
|---|---|---|
| one world, 1600x900 | 1152 | 1161 |
| one world, 2560x1440 | 1341 | 1363 |
| with the next behind its gate, 1600x900 | 2218 | 2226 |
| with the next behind its gate, 2560x1440 | 2461 | 2483 |

A world's buffers are as large in every world: 992 MB of these are one world's triangles, lists and light, the rest is the
picture. On a phone's settings one world takes 431 MB at 1600x900 and 634 at 2560x1440; the least the engine runs with
is about 210. Counted in Chrome at every texture and buffer made and destroyed (25 December 2026); the snow's next world was not
finished in time when it was read, its two last numbers are the others'.

`node demos/gorge/test/gorge-gpu-browser.mjs chromium memory` measures the table, `full` plays on a card that refuses.
