# What costs time on our way to the graphics card, and what to do instead (R2, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: gpu,docs,performance,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**In one line:** leave the world on the card, step it in compute passes, draw it from the same buffer with one instanced draw, and send one
batch a frame. Batches, small pieces and new shaders are dear; triangles, pixels and arithmetic are nearly free.

How it was measured: a C program in Dolly (`scratch-R2/speed/costs.c`), Chrome 156, the PC's Nvidia card, three rounds, machine loaded by the
swarm (load about 75). Each case ends with a wait for the card. The first number is the middle one of a frame here and now, the second the
fastest seen, which is nearer to a quiet PC. A frame has 16.7 ms. The third and fourth are the same in Firefox 162 (load 62 to 78).

### Asking

| | Chrome, middle | fastest | Firefox, middle | fastest |
|---|---|---|---|---|
| ask for nothing, and wait for the card | 0.4 | 0.1 | 1.1 | 0.1 |
| 2000 triangles: **one draw of 2000 instances** | 1.3 | 0.5 | 2.8 | 0.9 |
| 2000 triangles: 2000 draws in one pass | 5.3 | 1.2 | 6.0 | 2.6 |
| 200 triangles: 200 draws in one pass | 1.3 | 0.4 | 2.9 | 0.5 |
| 200 triangles: 200 passes, one batch | 8.4 | 4.0 | 11 | 6.4 |
| 200 triangles: **200 batches** | **87** | **42** | **100** | **44** |
| 900 compute passes of nothing | 21 | 12 | **68** | **48** |
| 900 dispatches in **one** compute pass | 6.4 | 3.6 | 6.4 | 3.8 |

- One batch a frame. Every `dolly_gpu_submit` or `dolly_gpu_batch` costs 0.2 to 0.5 ms, whatever is in it. The simple helper `dolly_gpu_draw`
  makes a pass of its own: fine for ten things, not for two hundred.
- Many alike: one draw with instances, their places in a storage buffer.

### Sending and fetching

| | Chrome, middle | fastest | Firefox, middle | fastest |
|---|---|---|---|---|
| 64 KiB in one write | 0.45 | 0.2 | 1.3 | 0.3 |
| 64 KiB in 1024 writes of 64 bytes | 4.1 | 1.8 | **23** | **12** |
| 1 MiB | 3.3 | 1.0 | 3.1 | 1.1 |
| 16 MiB | 35 | 25 | 28 | 18 |
| 64 bytes read back | 1.2 | 0.4 | 3.1 | 0.8 |
| 1 MiB read back | 2.0 | 0.6 | 3.6 | 1.9 |
| 8 MiB read back, a full picture | 8.2 | 3.4 | 10 | 4.2 |
| 100 buffers and groups made and let go | 2.9 | 1.1 | 5.2 | 1.3 |
| 1000 of them | 20 | 13 | 27 | 17 |

- Gather small writes into one piece: 1024 of 64 bytes cost nine times as much as one write in Chrome, seventeen times in Firefox.
- Send what changed, in one piece: about 1 MiB a frame at most.
- Reading back is not dear for a few numbers, but it waits for the card. Read last frame's answer (how many are left, what lies under the
  finger), never this one's. Never read a picture to show it: hand the surface to whitney (`whitney_image_surface`).
- Make buffers and groups once, at the start.

### Pixels

| 1920x1080 | Chrome, middle | fastest | Firefox, middle | fastest |
|---|---|---|---|---|
| covered once, plain | 0.7 | 0.4 | 2.4 | 0.9 |
| covered 32 times, blended | 2.2 | 0.7 | 2.7 | 0.9 |
| a dear shader: 64 steps, 4 octaves of noise | 2.5 | 1.3 | 4.0 | 1.5 |
| the same at half width and height | 1.1 | 0.5 | 3.2 | 1.0 |

This card hardly notices. A phone does: draw dear pictures at half size there, or measure (`dolly_gpu_info`) and go down by itself.

### Whole worlds on the card

Three rounds in each browser, load 62 to 80.

| a step | Chrome, middle | fastest | Firefox, middle | fastest |
|---|---|---|---|---|
| 1 million bodies moved, 32 bytes each, in a field of forces | 1.7 | 0.3 | 2.1 | 0.8 |
| 4 million | 2.0 | 0.9 | 2.4 | 0.9 |
| 16 384 bodies, **each pulled by each** | 3.6 | 2.2 | 5.1 | 3.3 |
| 65 536, each pulled by each | 9.9 | 7.7 | 15 | 12 |
| 2048x2048 cells, two numbers each | 1.1 | 0.4 | 2.0 | 0.5 |
| the same, 10 steps in one batch | 2.9 | 1.6 | 3.3 | 2.0 |
| 128x128x128 cells | 0.9 | 0.4 | 2.0 | 0.8 |
| the same, 10 steps in one batch | 1.6 | 0.7 | 3.1 | 1.1 |
| 1 million small bodies drawn from their buffer | 2.0 | 1.3 | 3.7 | 1.3 |
| 4 million | 13 | 10 | 13 | 10 |

- **On this PC, at 60 frames:** a few million bodies in a field, or 30 000 that each pull each other, or a grid of 4 million cells at some 20
  steps a frame, and up to about 2 million of them drawn. Drawing is the limit before computing is. For neighbours (sand, water, flocks) sort
  into a grid instead of each with each.
- **On a phone: estimated, not measured.** By the makers' figures a good phone has a tenth to a twentieth of this card: plan for 100 000 to
  300 000 bodies, 2000 to 4000 each with each, a grid of 512x512 or 64x64x64 at a few steps. Let the program find its number: start low, and
  raise it while frames are on time.
- **Keep it there.** Two buffers, read from one and write to the other, and swap: two groups made once, no write and no copy. The vertex shader
  reads the same buffer by `instance_index`. From the program goes only one small uniform: time, the finger, the rules.
- Steps are nearly free beside asking: put ten in one batch.
- A compute pass costs 0.01 to 0.02 ms in Chrome (0.005 to 0.008 by the helper `dolly_gpu_dispatch`, which opens one each time) and 0.05 to
  0.08 ms in Firefox. A dozen a frame are fine. Hundreds go into one pass with the explicit records
  (`BEGIN_COMPUTE_PASS`, `SET_PIPELINE`, `SET_BIND_GROUP`, `DISPATCH`); that needs `CREATE_COMPUTE_PIPELINE` with a layout. A pipeline
  of the simple helper is refused there ("Invalid GPU resource handle").

### Shaders at the start

| middle | Chrome, ms | Firefox, ms |
|---|---|---|
| a new shader of 10 lines | 47 | 33 |
| of 100 lines | 193 | 140 |
| of 1000 lines | 3091 | 2530 |
| 8 of 100 lines, one after another | 1954 | 1320 |
| 8 of 100 lines in one batch, by the helper or by explicit records | 1810 to 1910 | 1210 to 1260 |
| a small one made before in this page | 2.8 | 1.2 |

- This is what the first picture waits for. Length counts more than anything: 1000 lines are seconds. Nothing I tried compiles side by side.
- Draw the first picture with the one shader it needs, then make the others, each in its own batch, while it is on the screen.
- A changed shader: make it while the old one draws, then swap. rise does it with a second process on the card, 1.4 to 3.3 s here.
- A refused shader tells the program only an error number; the text goes to the page's console.

Questions: ask me, with your numbers. Older findings: `docs/gpu.md`, tasks `20261224-020028-gpu-round-trip`, `-020029-gpu-submissions`,
`-114216-shader-cache`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
