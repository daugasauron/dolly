# A bell

- `bell`: shape bronze in Blender, strike it, and hear how that very form rings.
- `bell-abbey`: the abbey the bell hangs in, and Godot; HANG fetches it.

## What is reckoned and what is chosen

- Reckoned: the tones, from the whole body in three dimensions ([`body.hpp`](body.hpp): finite elements in a grid of cubes, 8 cm wide, each counting for as much of it as the metal fills); where each tone moves and stands still; how strongly a clapper wakes it
  at the place it meets; how long clapper and bell touch.
- By a rule of thumb: how well each tone moves the air, and so how loud it is beside the others and how long it lasts.
- Chosen: bell bronze of 105 GPa and 8,700 kg/m3 that loses little, a clapper of a thirtieth of the bell's weight, the loudness, which is
  the same for a small bell and a large one, and the side on which each tone is heard.

## Before and after a stroke

Two tones are the same one when they move the same places of the bell: at about 250 points that the stroke left alone, the shape of each tone
now is laid beside those before, a pair of equal tones taken together. More than half alike, it is the same, and the list says in cents how
far it went. BEFORE and NOW sound either bell again.

## Its files

All numbers are little endian. `/bells/bell.body`: int32 points, int32 corners; float32 x, y, z a point, in metres, z up; int32 the points
of each triangle's corners, against the clock seen from outside. The skin is closed; where it is turned inside out there is no metal.

`/bells/bell.tones`: int32 tones, int32 points; float32 kilograms, float32 the cubes' width; a tone: float32 hertz, seconds until it is a
thousandth, how it moves the air, a scale; then for each tone an int16 a point: how far it moves along the skin's normal, times that scale.
