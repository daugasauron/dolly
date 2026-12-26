# What good graphics in Mojo still need

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: mojo,tina,gpu,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

### Can Mojo's compiler optimise much of the pipeline by itself? (25 December)

**Yes, inside one function. Not between the steps of a picture, and not where "looks the same" is enough.**

**What it does for us already.** It folds every call into the shader, computes what is known beforehand and drops what isn't used, so structs and small functions in the
source cost next to nothing. The lantern's room, 75,000 characters as Mojo prints it, takes 0.76 ms; written by hand in 3,700 characters it takes 0.49 ms.

**What it can't.**
- It keeps the exact result. That a shorter `atan2` is good enough for a picture, only a person can say.
- It compiles each step alone: kernel, corners, pixels. It doesn't merge steps, keep a result for the next frame, or choose fewer pixels or samples.
- It doesn't see the last part: the browser and the card's driver compile the printed text once more.

**What each step gained, measured on this PC:**

| step | who | gain |
|---|---|---|
| a short `atan2` | by hand | the room's pixels 0.76 to 0.56 ms, 26% less; most of the gap to the text by hand |
| each value written once printed as `let` | the compiler's printer | on a very long shader (676,470 characters): read by Chrome in 0.45 s, not 6.4; made ready in 4.2 s, not 6.0. Tried on the texts; the compiler that prints it so is not built yet |
| the card's own `exp` and `log2` | by hand | nothing to be seen in the frame rate; 1.3% less text |
| the lantern's glass as a picture | by hand | nothing to be seen in the time; simpler to write |
| `tune`: a colour read while the program runs | by hand | a new colour in about 0.15 s; by a compile it was 31 to 38 s |
| the compiler's checks of itself off | how the compiler is built | not measured in Dolly for these programs; about a third of a compile is the estimate |

**What I would do next, and why.** First the waiting compiler build: it brings `let`, real ifs and loops, and the compiler without its checks of itself. A picture's time is
fine on this PC (about 6 ms a frame), waiting for the compiler is not. Then `tina`'s stage as a finished object file: tried this evening, it
takes 10 s of a processor off every compile (28 to 17 for the lantern) and needs no change of the compiler. And a
measurement on a real phone, whose card is much slower: there the pixels may matter more than all of this.

### The task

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
| 3 | a kernel's result as a picture | about 14 lines, smooth reading and mip levels by the card | tina (corrected below) | none |
| 4 | ready shapes: ball, tube, floor, a grid's corners | about 23 lines | tina | no |
| 5 | light brighter than white, glow and the screen's curve in Stage | 5 lines, and a real glow, which this program lacks | tina | no |
| 6 | a short `atan2` for shaders in tina | the room's pixels 27% faster | tina, 7 lines | no |
| 7 | camera, `reflect`, `Vec3 / Float32`, `hash` | about 13 lines | tina | no |
| 8 | shadows from a light in the middle of a scene | not in this program: it reckons them for balls alone | tina (corrected below) | none |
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
- **The next place** is the 24%: `max` and `tina` are gone through again for each changed colour. Since looked into: "Waiting less for the compiler" at the end.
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

A stranger changes the lantern's colour and sees it in under 15 s on a quiet PC, and the same lantern takes under 130 lines. (Not reached: 171, from 200, `fill`
and `tune` in it. The 73 lines counted above were whole functions, and what replaces them takes lines too.)

### The interfaces wanted for 3 and 8 (25 December, 17:22; 3 is in tina since 6dd2e2271)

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

### A shader of 676,470 letters (25 December, 17:37; the shares by reading, the times measured)

R1 found that the house by the sea ends on a slowed phone while Chrome's graphics process makes one shader: its `draw` (676,470 letters), and a second of 314,961,
which looks like `sweep`'s `draw`. What they are made of, in shares of all letters, a value's own `var` line counted with it:

| | the house | the second | where it goes away | takes off |
| --- | --- | --- | --- | --- |
| `var vN: T;` at the top, one for each value (12,176 and 5,469) | 31 % | 30 % | 95 % are written once and read only inside that block, so `let` there: the waiting printer (`next/mojo-printer`) does it; the house's `plain.c` until then | 24 % net |
| the same operation three times over, for the three parts of a colour or a place | 17 % could go | not counted | printer or a pass: keep `vec3f` whole | up to 17 % |
| sampling a picture kept in a buffer: 5 copies of `halved`, 112 of a packed colour's reading | 22 % | 0 | the house: one call after choosing | 9 % |
| of that, unpacking a colour in 18 lines | 15 % | 0 | printer: `unpack4x8unorm`, named by an intrinsic | 11 % |
| `outdoors` twice, `haze` twice | 24 % | 0 | the house: call each once | 12 % |
| the library's exp, log2 and atan written out | 6 % | 12 % | tina: `exp` and `log2` over LLVM's intrinsics, which the printer already prints as WGSL's; atan wants an entry in the printer | 4 % and 11 % |
| a struct copied whole to change one part (`v6567_3 = v6566_3`) | 3 % | 3 % | printer: hand on the parts that didn't change | 3 % |

The shares overlap, so they don't add up. The cause under all of it is that a kernel is one function: whatever is called five times stands there five times.
The printer has no functions of its own (every text has the entry point alone); printing a `@no_inline` Mojo function of plain values as a WGSL `fn` would be the general answer, and
is a bigger piece of work, not looked at yet.

The short atan2 is no part of the house's trouble: it has no atan2, only four atan (1.5 %).

**The variables are what makes Chrome stand still.** The same texts with `let` for what is written once (`scratch-17/t18/let.py`), on the real card in Chromium, means
of four rounds by turns, load 50 to 59, a number changed each time so that no cache answers, in seconds:

| letters | read, as it is | with `let` | pipeline, as it is | with `let` |
| --- | --- | --- | --- | --- |
| 676,470 | 6.4 | 0.45 | 6.0 | 4.2 |
| 314,961 | 1.19 | 0.18 | 1.88 | 1.52 |
| 130,443 | 0.31 | 0.07 | 0.73 | 0.52 |

Blank lines cost nothing. The house's texts come from the printer in use now; the one waiting for the core round prints `let` and real ifs already, which is a reason for that round.
Not tried: the house built with it, and a slowed phone.

Still wanted from the printer, in this order: `unpack4x8unorm`, a struct's unchanged parts, whole vectors. They shorten the pipeline's making, if anything; not measured.

### A colour read while the program runs: `tune("name", value)` (25 December; in tina since 59d4ef588)

`tune("gold", Vec3(0.85, 0.32, 0.05))` reads a file `tune` each frame, a line `gold 0.85 0.32 0.05`, and gives the value in the program where there is none.
13 lines for a `Vec3`, about 20 with one for a single number. Knot in Dolly, Chromium, at load 60 and 16 frames a second: from another program's writing the file until the
picture on the page has the colour, 91 to 249 ms, the middle one 154 (12 of 12 seen); a reading takes 0.2 ms of a frame. A changed colour in the source takes a compile, 31 to 38 s at that
load. It can only change what the program gives its scene, not the shader's own numbers. A reader can meet the file half
written: then the last good value holds. The lantern uses it for its amber light. One terminal alone can't write the file while a program has the page: it is for a window beside a terminal.

### Built on next/tina-graphics, 25 December, evening

Five commits on eb1cf3c58 (the last, be3bacca3, gives the triangle the same camera), each type-checked, all played from their sources in Dolly. tina-mojo is built from them since 19:49; windfield is not.

- **Stage's shape** (c2090f033): a frame has the page's or the window's shape, at most `pixels` of them (1,000,000 unless said; the lantern 600,000), enlarged smoothly above that.
  Played: a PC's page 1280x800, a phone's 390x760 and turned 844x390, in Chromium and Firefox; in cher as a window of its own and beside a terminal. An upright frame sees as wide as a square one.
- **exp, exp2, log2 by the card** (d46b9cbfb), used by windfield. Against the library's, 65,536 numbers each: exp and exp2 at most 0.0014% off, log2 at most 0.000002.
  windfield's 28 shaders have 838,085 letters for 848,810 (1.3% less), the program 1,223,696 bytes for 1,234,416. Frames a second by turns, load 55: old 33, 23, 29, new 28, 26, 32: no
  difference to be seen. The pictures are the same to the eye. So this is tidiness, not speed.
- **`Picture.fill`** (6dd2e2271), used by the lantern's glass and by the glow. Glass from a picture against glass from the buffer: 16,596 of 2,396,592 values differ, each by 1 of 255. A frame,
  four by turns, load 67: buffer 5.8, 8.4, 5.3, 6.0 ms, picture 5.2, 6.3, 7.3, 5.7: no difference to be seen, against what was expected above. Its compile was 43 s after the buffer's 60 s, but
  always second in line, so that says nothing yet.

### The copy to open: work/swarm/serve-17-lantern (25 December, 20:28)

`DOLLY_PORT=PORT node demos/tina/serve.mjs` in that folder, path `/play/`. Branch next/tina-page. The image is 7.9 MB; the lantern runs from the start, over a still picture until it has drawn.
Played with the built image in Chrome (PC, and a phone's page by finger) and in Firefox (PC): colour, turning, growing, a changed number compiled, a mistake shown, the knot. Not on a real phone, and not
compiled in Firefox at a phone's size. `demos/tina/test/draw-browser.mjs` passes in Chrome (200 s) and Firefox (202 s).

**A running picture doubles the time of a compile.** The lantern with one number changed, by turns in one page in Chrome, load 62 to 67: alone 37.1, 34.9, 37.0 s; beside the running lantern 70.2, 74.6, 85.4 s,
and the picture then has 12 to 14 frames a second. Why is not looked into. So the page ends the program during a compile and leaves its last picture standing.
On the page, one start in Chrome, load 64 to 70: the first compile 63 s, the next two 46 and 41 s. In the full plays, three at a time, load 66 to 68, the first compile
took 110 s (Chrome, PC), 98 s (Chrome, phone's page) and 79 s (Firefox). With the lantern running on it had been 158 s and 181 s (Chrome, PC and phone's page, load 68 and 70).
On a PC with nothing else to do it is not measured.

### Waiting less for the compiler (25 December, 20:30 to 21:15; Chrome, compiler as it is; `scratch-17/t20/`)

**Tina's stage, compiled once into an object file, takes about 10 s off every compile.** The lantern then needs 17 s of a processor, not 28.

Where a compile's time goes, each with a changed number, seconds of a processor, two rounds, load 47 to 66:

| program | seconds |
|---|---|
| prints a word | 9.2, 8.8 |
| opens the device | 14.1, 13.4 |
| tina's stage, nothing drawn | 25.2, 23.1 |
| triangle | 25.8, 23.9 |
| knot | 27.4, 26.7 |
| lantern | 29.8, 28.0 |
| lantern, unchanged: from the cache | 3.1 |

So most of it is the stage: windows, input, the picture's buffers, the glow. It is the same in every program, and the compiler goes through it again for every changed letter.

**What can be kept:**

| way | wins | why |
|---|---|---|
| a precompiled package | nothing more | `tina`, `max` and `std` are that already. A package holds the parsed source only; the compiler's cache holds a program as a whole, so one letter misses it |
| a compiler that stays loaded | at most 3 s of 28 | the unchanged program's 3.0 s are all of its start, reading the packages and the link. And it has no such mode: that would be a change of the compiler |
| **the stage as an object file** | **10 s of 28** | tried, below |
| `-O1`, `-g0` | nothing (25.6 to 27.6 s) | |
| `-O0` | does not compile the lantern | not looked into |

**The trial.** `tina.stage` is a thin caller of twelve C functions; the stage itself is behind them in an object file (238 KB, made once in 36 s), which `mojo build` links. The three examples are
unchanged. By turns, each time with another number, load 55 to 94:

| | today, processor | kept, processor | today, by the clock | kept, by the clock |
|---|---|---|---|---|
| triangle | 24.2, 22.7 | 14.9, 15.3 | 26.5, 26.0 | 15.8, 15.3 |
| knot | 25.0, 25.4 | 14.7, 15.9 | 25.7, 27.9 | 14.5, 19.0 |
| lantern | 27.8, 28.6 | 17.0, 17.9 | 29.0, 33.1 | 18.5, 19.3 |
| lantern, compiler's cache empty | 28.9, 26.3 | 17.9, 18.1 | 32.6, 27.7 | 18.8, 19.1 |

Pictures the same to the eye; a key, dragging and Ctrl+C work; frames a second 33/37/23 today, 32/33/27 kept.
Not tried: in a window of cher or whitney, Firefox, and an error's own text, which the trial only prints.
`tune` gives the same picture in both.

**What it needs:** tina's package only (`tina-mojo`, and what stands on it); not the compiler, `max` or the core. It should act beside `MODULAR_PRODUCTION`, which shortens another part; both together are not measured.
**What is left** is 6 to 8 s above the 9 s of a program that prints a word.

The first compile of a session was 47 s where later ones took 28 to 30. The compiler's empty cache is not the reason (last row). The browser translating the compiler as it first runs would explain it; not shown.

**Why a compile takes twice as long beside the running lantern: processors, on this full PC.** What the compiler's own thread did, in seconds, by turns, load 50 to 63:

| beside it | by the clock | it ran | it waited for a processor | it slept |
|---|---|---|---|---|
| nothing | 35.0, 34.0 | 28.1, 27.0 | 7.0, 6.9 | 0.0, 0.1 |
| the lantern | 72.2, 50.5 | 31.5, 28.4 | 40.1, 21.7 | 0.6, 0.4 |
| a program that only reckons, no picture, no files | 51.9, 50.1 | 28.3, 28.1 | 22.8, 20.8 | 0.8, 1.1 |

- It hardly ever sleeps, so it does not wait for the kernel or the card's thread. It runs about as long as alone, so memory is a small part at most (0 to 12% more).
- A program without any picture slows it about as much. Linux shares a full PC between sessions, not threads (`autogroup` is on), so a second busy thread in the same
  browser takes from the compiler's share. On a PC with free processors the compile should hardly slow down; that is a conclusion, not measured, as this PC was never free.
- The page's rest during a compile helps on a full machine or one of few processors, and costs nothing else. It can stay.

### The stage compiled with the package (25 December, next/tina-page b86894d58 to 8cb464842; built copy `serve-17-kept2`)

`tina.stage` is now a thin caller. What it calls (`kept.mojo`: window, glow, show, keys, drag, `tune`) is compiled once, when the package `tina-mojo` is built.

| processor seconds in Dolly, first / later compile | whole, as today | kept |
|---|---|---|
| lantern | 35.8 / 24.0 | 25.7 / 17.2 |
| triangle, one compile | 22.8 | 14.7 |

- **How a program finds it.** The object lies as `/usr/lib/dolly/process/libdolly-tina-stage.a`, where `cc` links each host module's client from by itself. tina is no host module, so this
  uses that folder beyond its name. Without it each `mojo build` would need an option.
- **It can't go stale unseen.** The recipe's pins rebuild it at any change of tina, `max` or the compiler. A mark over all of them stands in the names of its functions, so an
  object of another build does not link: `undefined symbol: tina_stage_<mark>`. Whoever changes tina's sources in a session runs `slop /usr/share/tina/make.slop` (53 s);
  sources precompiled by hand without it stop with `unable to locate module 'made'`.
- **The same behaviour**, in Chrome, played against `serve-17-lantern`: each error's text and path, Ctrl+C (130), another size, a second start, a lost graphics device, the page, a
  cher window. Firefox: the page at a PC's size (compile 72 s at load 83, the mistake's text the same); at a phone's size too (64 s at load 64); in a window not yet.
- **whitney, cher, windfield, adele, enya** use no `Stage` and gain nothing. The same way would serve whitney's own drawing; nothing was changed there.
- **Bitcode in the package** instead of an object works too, but costs 4 s more a compile: the host's compiler gives it out only unoptimised.

### Why the first compile takes longer

- The browser translates the compiler. The trace of a first compile has 35.8 s of processor against 24.0 for the next; 10.2 s of it are V8's `TopTierCompilation`, 1.1 the quick first
  translation, 0.5 the check of the module (`scratch-17/t20/first-1.json`).
- **It isn't only the first.** The page forgets a program's translated code 5 s after its last run if the program is larger than 64 MiB (`page/process-supervisor.mjs`); the compiler has 89.
  Whoever thinks for 15 s between two compiles pays again: 27 s of processor against 15 in Chrome, 21 against 14 in Firefox. Kept, the code holds some 340 MiB in Chrome and 750 in Firefox. The page side is R1's.

### A compile without graphics

A function alone, which writes a table of numbers, compiles in **3 to 5 s** (first 10 to 24), an object of it in 2. So a program whose rule is a function of few numbers should not compile its kernels
for a new rule: the running program takes the rule's table. `demos/universe` (branch next/tina-page) is built on that.
A compiler may also wait for its source: started on a link to `/dev/stdin`, it reads the program once it is written. It holds the translated code meanwhile.

### Pictures a second on our virtual screens say little

`demos/universe`, 1.4 million bodies, page 1440x900, Chrome 156 on Xvfb, load 68 to 78, one run each (`scratch-17/t25/pace.mjs`):

| | one universe | two | animation frames the page itself gets |
|---|---|---|---|
| as played | 5.5 to 17 | 9 | 8 to 17, 10 |
| the same, only the copy into the canvas left out (`NOCOPY=1`) | 61 to 134 | 81 | 42 to 55 |

The card works 0.8 to 1.8 ms a picture in both. So a low pace in a play here is the way from the browser to the virtual screen, which R1 saw with Godot too; how fast it is on a real screen is not measured.

**A small program without graphics: compile only what the visitor wrote (26 December).** The universe's laws are one function of two lines. In a headless tab, load 67 to 77, one after another, seconds:

| compiled | first | later, a new text each | link |
|---|---|---|---|
| a whole program that prints 256 numbers | 26.1 | 16.1, 14.4, 12.5 | in it |
| an object with the function alone, linked to a C program made beforehand | 11.1 | 10.4, 10.1, 9.4 | 0.9 to 1.5 |
| that object with `-O0` | 6.7 (after another compile) | 6.0, 5.7, 6.5 | not measured apart |

The runs of the first two rows were by turns, those of the third by turns with the object in a second tab (there 9.1 to 9.8 s). A text that differs in a comment only takes 1.4 to 2.1 s: the compiler finds it in its cache. So about 4 to 5 s of the last row are spent on any new text, however small; on the PC itself it is 1.3 processor seconds. What they are is not looked into; it is the first thing to measure with the compiler built with `MODULAR_PRODUCTION`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
