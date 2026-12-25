# What good graphics in Mojo still need

- STATUS: OPEN
- PRIORITY: 200
- TAGS: mojo,tina,gpu

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What was to be done.** The owner's question, answered with a program: `scratch-17/t16/lantern.mojo`, 200 lines without the blanks, on tina as it
  stands on `swarm/mojo-production`. A lantern of coloured glass in a dark round room. Kernels grow its openings (a reaction of two substances); what comes through
  them is all the light: it falls on floor, wall and six balls, which cast shadows and mirror it, and shows in the dust. Drag turns it, 1 to 4 and the
  space bar grow other openings. Pictures: `scratch-17/t16/c-5s.png`, `c-dragged.png`.
- **What the answer is.** The language and the card are good enough. Waiting for the compiler is what hurts: **36 to 39 s for each
  changed colour**. After that, tina: some 73 of the 200 lines are not about this lantern.

### In order

| | what | gain | where | core? |
|---|---|---|---|---|
| 1 | the compiler's checks of itself off | 41% of a compile by the trace, about a third by earlier measuring | done, `swarm/mojo-production`, not built | yes, `mojo-compiler` |
| 2 | keys from Stage | 18 lines, and no second reader of the pointer | tina | no |
| 3 | a kernel's result as a picture | about 14 lines, smooth reading and mip levels by the card | tina and `max` | `max` |
| 4 | ready shapes: ball, tube, floor, a grid's corners | about 23 lines | tina | no |
| 5 | light brighter than white, glow and the screen's curve in Stage | 5 lines, and a real glow, which this program lacks | tina | no |
| 6 | a short `atan2` for shaders in tina | the room's pixels 27% faster | tina, 7 lines | no |
| 7 | camera, `reflect`, `Vec3 / Float32`, `hash` | about 13 lines | tina | no |
| 8 | shadows from a light in the middle of a scene | not in this program: it reckons them for balls alone | tina, `max` | `max` |
| 9 | the compiler's other passes; SLP off for WGSL | SLP: 3% of a compile; the rest unknown | upstream's sources | yes, `mojo-compiler` |

"Core" here means a rebuild of Mojo's packages and what stands on them. Nothing needs the kernel, the seed, libc or `gpu@0`.

### 1. What a person must write too much of (tina)

Counted in `lantern.mojo`, lines without the blanks; a function counts whole where tina could have it.

- **Keys: 18 lines** (`typed`). Stage reads the records and drops all keys but Ctrl+C. A program that wants one reads the records itself, and must then
  repeat Stage's own handling of the pointer, or dragging breaks. Way: `stage.keys()`, as `stage.drag()` is.
- **A picture out of a kernel: about 14 lines** (`cell`, `shining`'s own smooth reading, the turn-taking). A kernel writes words; a `Picture` is made only from
  lists of the program or by drawing on it. So the glass is read four cells at a time, wrapped by hand, without mip levels, and Float32
  goes through `bitcast` since a buffer is UInt32. Ways: `Picture` from a `Buffer` (a copy on the card) with its halves made there; a buffer of Float32.
  The copy needs a function beside `mojo_gpu_texture_write` in the package `max`; a kernel that writes a texture directly would need the printer too.
- **Shapes: about 23 lines** (`square`, `body`, `room`). Which corner of which triangle this is stands in `knot.mojo` as well. Way: `grid(i, across) -> Vec2` alone takes the
  dull part away; `ball` and `tube` on top of it.
- **Bright light: 5 lines** (`finished`). Stage's picture ends at white, so each shader applies the screen's curve itself, and a glow around the lamp is not
  possible: that needs the whole bright picture first. tina has the format (`LIGHT`), Stage does not use it.
- **Camera and small arithmetic: about 13 lines**, again in both programs: turning and lifting an eye by dragging, a distance that fits a
  narrow page, the mirrored direction, division of a `Vec3` by a number, a random number from a place.
- **Shadows.** `Pass.light` is for a sun. A lamp inside the scene needs six pictures of depth or one of distances. Here balls are reckoned exactly, which
  works for nothing else.

### 2. What the compiler takes time for

Chrome, 25 December, 16:45 to 16:51, alone on the card, the two programs by turns, each time with another colour:

| | knot (73 lines) | load | lantern (200 lines) | load |
|---|---|---|---|---|
| first of the session | 54.4 s | 66 | 38.6 s, after knot | 63 |
| second | 31.1 s | 65 | 35.9 s | 69 |
| third | 32.3 s | 76 | 38.1 s | 76 |

**Nearly three times the program costs 5 s more.** Some 30 s are there for any drawing program. Other plays at the same load took 60 to 132 s for the lantern
(16:14 to 16:44), when other plays were not kept away: the PC's mood is larger than any difference here.
Starting it takes 2 to 8 s until the first picture.

Where it goes: one compile of the lantern with V8's sampler on, 150 s instead of 37, load 73. Only the shares count.

| stage | share |
|---|---|
| MLIR's verifier, between the passes | 28% |
| Mojo's verifier of parameters | 12% |
| Mojo's own passes on the program (inlining 5%, dead symbols 3%, lowering 2%, ...) | 24% |
| instantiating generic code | 14% |
| LLVM on the card's functions (a third of it the vectoriser SLP, whose work WGSL can hardly use) | 10% |
| Mojo's passes on the card's functions | 5% |
| parsing, with loading `std`, `max` and `tina` | 6% |
| files, link, rest | 2% |

Printing WGSL is 0.05%. The main program's own LLVM does not show: next to nothing, or counted under another row.

- **The first two rows, 41%, are what `MODULAR_PRODUCTION` leaves out**, or most of it: it keeps two runs of the second. Before, on the smaller `kernels.mojo`, a later compile was 32% shorter
  without them. That would make the lantern's 37 s about 25 s: an estimate until the build.
- **The next place** is the 24%: `max` and `tina` are gone through again for each changed colour. Not looked into: whether their functions can be kept
  instantiated in the package or the cache.
- **No compile at all** for a colour: a number the program reads while it runs, as `live` does for C. Outside the compiler, and the
  only way to under a second. Not tried for Mojo.

### 3. What the card does slowly because of the WGSL Mojo prints

Little, on this card. A whole frame of the lantern, 960x600, four samples, each waited for (nvidia blackwell, 60 frames each, load 70):

| | ms |
|---|---|
| nothing drawn | 2.0 to 2.2 |
| 16 steps of growing | 0.9 more |
| the room | 2.9 more, with 1 step of dust instead of 28: 0.3 |
| lantern and balls | 1.5 more |
| all | 6.3 |

The 15 pictures a second of the plays (load 75) are therefore not the shader's doing. The knot had the same rate; the test's
screen is a likely cause, not measured here.

The room's pixels are the most expensive step. The same text on a bare page, by turns, the card's own timestamps, medians of 41 frames, load 67 (`scratch-17/t16/bench.mjs`):

| | 960x600 | 2560x1440 | bytes that differ (960x600), at most by |
|---|---|---|---|
| as Mojo prints it, 75,000 characters | 0.76 ms | 3.70 ms | |
| the same, with WGSL's `atan2` | 0.60 | 2.96 | 8 of 2.3 million, 1 |
| the same, with a short `atan2` of 7 lines | 0.56 | 2.74 | 147, 1 |
| the same, with WGSL's `atan2` and `asin` | 0.63 | 3.10 | 10, 1 |
| written by hand, 3,700 characters | 0.49 | 2.43 | 211,438, 6 |

- **Mojo's text takes one and a half times as long as the hand's, and three quarters of the difference are `atan2`.** The standard library's guards subnormal numbers and carries a
  correction for the last bits: some 150 lines, run 28 times a pixel. The same library's `asin` is short and faster than the card's.
- **Way:** `atan2` in tina's `vectors.mojo` (the 7 lines stand in `scratch-17/t16/texts.py`): no rebuild of the compiler. Or the printer learns `llvm.atan2` and `stdlib.patch` calls
  it for WebGPU, as `sin` and `cos` do: a compiler build, and by the table slower.
- The remaining quarter is not looked into. Loops and ifs are as one would write them; the slow block loop of `01-wgsl-loop-of-blocks` is gone.
- A phone's card is much slower than this one. Not measured there.

**The printer refused nothing**: `asin`, `atan2`, `** 3`, structs, nested loops, early returns and optional branches ran at the first try. The one wrong
picture (dark glass) was my own seeds, which died.

### Done when

A stranger changes the lantern's colour and sees it in under 15 s on a quiet PC, and the same lantern takes under 130 lines.

### The interfaces wanted for 3 and 8 (25 December, 17:22; no code)

**Correction: neither needs `max`.** Written above from the copy that is missing; a pass can do it. Read from the sources, not tried.

### 3. A kernel's numbers as a picture

A pixel's function can read a buffer already (the lantern's do), and a `Picture` can be drawn on. So the whole copy is one triangle over the picture:

```mojo
struct Picture:
    def fill[A: TrivialRegisterPassable, //, colour: def(Int, Int, A) thin -> Vec4](self, device: Device, scene: A) raises:
        """Every pixel by the function, as `run` does a buffer's words."""
```

In the lantern:

```mojo
def opening(x: Int, y: Int, cells: ReadWords) -> Vec4:
    return Vec4(cell(cells, x, y, 1))
...
glass.fill[opening](stage.device, read_words(cells[0]))
...
var low = scene.glass.sample(Vec2(turn, up / BAND * 0.5 + 0.5), 0)[0]   # smooth and round the lantern, by the card
```

`Format.LIGHT` holds it (16-bit floats; 32-bit ones are not read smoothly on every card). `glow.mojo`'s `_draw` is most of the code: some 15 lines. It takes four reads of a buffer
and eight remainders out of each of the 28 steps of dust, so it should be faster as well; the bench can say that before anything is built.
With it the growing itself could be a `fill` from one picture onto another, without bit casts and turn-taking of buffers.

**What does need `max`:** smaller copies (mip levels) of a drawn picture: `mojo_gpu_texture` gives one view, of all levels, and a pass draws on level 0. Wanted:
`mojo_gpu_texture_level(view, level, *its_view)`. The lantern has no use for it, a floor of tiles would.

### 8. Shadows from a lamp in the scene

Six pictures of depth, one for each side of a cube around the lamp, with what is there (`Pass.light`, `DepthTexture`):

```mojo
struct Lamp(Movable):
    def __init__(out self, device: Device, side: Int = 1024) raises
    def camera(self, at: Vec3, side: Int) -> Camera          # Its view through one side: a program puts it in its scene,
    def begin(self, device: Device, side: Int) raises -> Pass  # and draws its shapes' depths, as for the eye.
    def shadow(self, at: Vec3) -> LampShadow                  # For the scene of the picture.

struct LampShadow(TrivialRegisterPassable):
    def lit(self, place: Vec3, normal: Vec3) -> Float32       # 0 in the shadow, 1 out of it, between at its edge.
```

```mojo
for side in range(6):
    var seen = lamp.begin(stage.device, side)
    seen.draw[body](Scene(lamp.camera(LAMP, side), ...), vertices=..., instances=...)
    seen.end()
```

Some 50 lines in tina. It takes six textures of the 16 a shader may read. Edges have one width: a lamp's soft shadow, wider further away, is another
piece of work. **What does need the core:** a real cube texture (one binding, no seams between the sides): `max` for its layers and the printer for its type. I'd not ask for it before the six
pictures have shown a fault. User: neither program; the lantern's balls are reckoned exactly and look better. So not before a scene needs it.
