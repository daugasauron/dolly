# Gorge

An engine whose worlds are functions: one file says how far any place is from something solid and what it is made of,
and the graphics card makes the triangles, the light and the picture from it. Written in Rust on `gpu@0`. Nothing of a
world is downloaded.

- `canyon`: a gorge with a temple cut in its end, after the Treasury at Petra; 62 million triangles.
- `city`: a street at night in the rain, lit by nothing but its own signs, lanterns and windows; 62 million. What its wet road and its
  glass mirror is traced: a ray for every fourth pixel goes through the world's own field, and `polish.wgsl` shares what
  they met among their neighbours and the frames before. It rains now harder, now less. A taxi, another car
  and trains come and go. The signs' letters are distances, made
  from Noto Sans JP Bold; the letters over the picture are Iosevka Term's, also as distances (both SIL Open Font License).
- `reef`: corals, shoals and a wreck under sixteen metres of water, the sun in moving beams, through two arches; 56 million.
- `snow`: a forest of pines at night, a frozen lake and a hut, under northern lights that move.
- `cave`: a cavern under the mountain, lit by crystals, by what lives in it and by one hole in its roof.
- `minster`: a church of stone in the morning; the sun's light takes the colours of the glass it comes through.

- `gorge`: a canyon of 62 million triangles, made and drawn on the graphics card.
- `gorge-build`: the renderer, compiled inside Dolly by Cargo.

It walks by itself, through every gate, until somebody takes over: a key, a click or a finger, from where one stands. Twenty seconds after the last key, or at
once when Escape gives the mouse back, it goes on.

Walk by W, A, S, D and look by the mouse, which a click gives to the program and Escape takes back; Shift runs, the arrows
walk and turn, Space stops the walk and starts it, N goes to the next world, Ctrl+C leaves. By fingers the left thumb walks and, further out, runs, and the right one looks.

`src/walk.rs` is who walks: steps of 1/120 s whatever the rate of the pictures, along whatever stands in the way at any slant, up what is no higher than 0.6 m,
slower the steeper. Straight at a wall one goes along it. The field is no distance there: round everything with a cheap bound it is a hand's breadth in the open, so only where it
ends is it trusted. `gorge walks`, natively, sends a hundred through each world, at 6 to 144 pictures a second, and fails if one gets into the rock, or
where none can leave. It also lets the walk that goes by itself (`src/guide.rs`) through all six worlds and from a hundred places in each. Run it after every change to a `field`.

What stands and walks about in a world is a line of its file each (`//@ thing person 5.4 1.0 103 yaw 0.1 walk 1.2`, `src/things.rs`).

Each world has a gate into the next: an arch of the railway in the street opens on the reef, an
arch of the reef on the canyon, the temple's door on the forest, a tunnel in the ice on the
cavern, whose far end is the minster's, and that one's west door on the street. The world behind it is made while one walks, a little in each picture, and is drawn where the gate is seen. `//@ from` says where one comes into a world, `//@ gate WORLD` where one leaves it (`src/gate.rs`).

A world is one file in `src/worlds`, with a few `//@` lines for the engine (the water's
height, the sun, the walk, rain) and these functions:

| | |
|---|---|
| `field(p)` | metres from the nearest surface, below nothing inside it; rises by `STEEP` a metre at most |
| `kind(p, n)` | a number from 0 to 1 kept with each corner, for `matter` to tell one material from another |
| `coarse(p, slope)` | colour and glow as far light finds them: what the bounced light is made of |
| `matter(p, face, kind, wear, way, far, wide)` | what the eye sees: colour, face, roughness, glow |
| `sky(way, sun)`, `haze(p, drift)` | above, and in between |
| `in_air(p)` | the colour of the sun's rays there, for a world whose light comes through glass |

`npm run image -- gorge` builds it. `src/still.rs` draws the same worlds natively, without a window:
`cargo run --release -- OUT.png canyon at=0,104 look=0,0.1`.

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

`node demos/gorge/test/gorge-gpu-browser.mjs` walks in the browser and checks where that leads; `memory` measures the table, `full` plays on a card that
refuses, `times` tells how even the pictures come. `GORGE_SAYS=FOLDER gorge` writes where one is in every picture and what it costs.
