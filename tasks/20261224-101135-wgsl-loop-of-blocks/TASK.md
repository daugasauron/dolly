# Mojo's WebGPU kernels run 12 to 19 times slower than the same kernel with ifs and loops

- STATUS: DONE
- PRIORITY: 300
- TAGS: mojo,gpu,performance,unlock

## State

Found by the demo swarm of 24 December 2026. The printer writes ifs and loops since round/mojo, 25 December (`WGSLKernel` and `Flow` in
`demos/mojo/target/patches/compiler.patch`); the old form is gone, for irreducible graphs and barriers too. Dolly's own compiler built with it passes. OPEN until the round has it.

### In Dolly, 25 December, 07:32

`demos/mojo/test/mojo-browser.mjs` passes in Chrome and in Firefox 162, on the card: pointers, tiles with the matmul's barriers, printing, the
random control flow with barriers and atomics, and presenting. 20 of 20 kernels compared have the text the native printer gives.

deep-hedger's fit (eight kernels), AAPL, 208 contracts, 1,024 paths, Chrome on the card, two runs each, ms an iteration's part:

| | before | after | native |
|---|---|---|---|
| forward | 58, 62 | 35, 37 | 9 |
| adjoint | 221, 225 | 129, 126 | 63 |
| sums | 30, 36 | 15, 15 | 11 |
| 40 iterations of the fit, once, s | 12.8 | 7.5 | - |

Its gradient check and those 40 iterations print 33,221 numbers, all equal before and after.

### The printer alone, 25 December

The printer was compiled natively against LLVM and fed the kernels' own IR (`mojo build -D DUMP_GPU_LLVM=1`). The old printer built in the
same way gives Dolly's text in 21 of 21 kernels compared.

| kernel, on this PC's card (blackwell) | blocks | before, ms | after, ms | text ready, s |
|---|---|---|---|---|
| the room, 2560x1440 | 311 | 20.7 | 0.77 | 16.3 to 2.6 |
| thought-stairs' picture, 1600x900 | 114 | 34.1 | 2.07 | 0.28 to 0.52 |
| the compositor, 1600x900 | 24 | 0.146 | 0.027 | 0.10 to 0.20 |

One session a row, in turns, the card shared with other plays (load about 38): read the ratios. The compositor's bytes are equal.

- **Random graphs:** 600 integer kernels, each with three bounds on its loops, 217 with barriers, 189 with loops entered in several places,
  against an interpreter of the IR: 1,800 of 1,800 runs equal in Chrome, 360 of 360 (the first 120 kernels) in Firefox. They found two faults
  first: a thread that had returned ran on while others waited at a barrier, and nesting beyond Chrome's limit (62 ifs pass, measured).
  They hold no atomics.
- **What stays in the round:** `demos/mojo/target/test/flow.mjs`, a fixed seed: random control flow that the host and the kernel both run, and
  barriers with atomics. Mojo's source can't make a loop with several entries, so those are tested by the random graphs alone.
- **Floats:** of the room's 14,745,600 bytes 227 differ, by 1 at most; of thought's numbers 1,418,127 differ, 55 by more than 0.00001, at most by
  0.00026. plain.c's text, another structured form, gives the same difference in thought. The cause is unknown.
- **Firefox** makes a pipeline of eight real kernels, the room's of 427 blocks in 4.8 s (42.6 before).
- None of 36 real kernels is irreducible; one has a barrier.

`plain.c` and the recipe lines that call it are on demo branches only; each goes when its branch moves to this compiler.

## The finding

**What was to be done:** a room of windows, drawn at 2560x1440 by one Mojo kernel a pixel (shakira, `demos/shakira/room.mojo`, `draw`).
**What stopped it:** 28 ms a frame on the card in Dolly, so a letter came 216 to 362 ms after its key.

### Measured, 24 December, 10:10, Chrome 156's WebGPU on this PC's card (nvidia blackwell), load 35

`SWARM_NICE=5 SWARM_GPU=1 heavy bash scratch-01/room/twotexts.sh`: a bare page without Dolly, one scene, the same kernel in two
texts, three rounds of four frames in turns, the card's own timestamps around the pass.

| | as Mojo prints it | with ifs and loops |
|---|---|---|
| 2560x1440, ms a frame on the card | 22.46, 22.24, 22.47 | 1.81, 1.92, 1.67 |
| 1280x720 | 5.95, 6.01, 6.27 | 0.34, 0.31, 0.31 |

The two pictures are equal in every byte (14,745,600 and 3,686,400). Compiled natively with CUDA the program's frame takes 1.3 to 2.2 ms.
The clock around submit and wait says 0.2 to 0.4 ms more than the card, so the time is on the card, not in the processor or in translating.
Translating the text, once: 19.0 s and 9.8 s at first, 2.3 s and 4.0 s in the next browser; one run each, so no claim there.

Not the cause: the virtual screen. A page that only clears a 2560x1440 canvas gets 13.6 pictures a second there (scratch-10/sweep/bare.mjs,
41.0 at 1280x720). That is a second limit, of our test screen, on top of this one; the figures above present nothing.

### Where

`demos/mojo/target/patches/compiler.patch`, `WGSLKernel::print()`: "control flow is a block number in a loop, which expresses any CFG":
`loop { switch bb { case N { ... bb = M; } } }`. The room's kernel is 316 blocks and 11,541 variables of the whole function.
Why that is slow on the card is a guess: the card's compiler can no longer see which threads come together again, nor how short a value lives.

### What it unlocks

Every Mojo program on WebGPU in Dolly with branches or loops in its kernels: cher, whitney, the Mojo terminal, sweep's city, drumhead, MAX's
own kernels. Only the room's `draw` is measured; the gain of a kernel of a few blocks may be nothing.

### Ways

1. **In the printer** (the right one): write the structured form from LLVM's dominator tree and loops, which it has there anyway. The algorithm is
   short (Ramsey, "Beyond Relooper", ICFP 2022) and stands written and running in `demos/shakira/plain.c` on `swarm/wm-3d`, 260 lines, which
   works on the printed text. An irreducible graph and barriers keep today's form. Cost: Mojo's compiler package and what is built with it
   anew; no kernel, seed, contract or page change.
2. **After the compiler**, as the room does: `plain PROGRAM` rewrites the texts inside the finished program, in place. Costs a recipe line for each program.

### Done when

`twotexts.mjs` with the printer's own text gives under 3 ms at 2560x1440 with equal pictures, and Mojo's WebGPU tests pass.

### A second kernel, 24 December, 10:43

The city's picture kernel (`demos/sweep`, 218 blocks) on a bare page in Chrome, the same data, three rounds of four frames, the card's own timestamps; a play may have run beside it.

| | as Mojo prints it | with ifs and loops | bytes that differ |
|---|---|---|---|
| 1600x900 | 24.03, 24.01, 24.11 ms | 0.57, 0.57, 0.57 ms | 0 of 5,760,000 |
| 2560x1440 | 49.95, 50.29, 50.26 ms | 1.37, 1.75, 1.37 ms | 0 of 14,745,600 |

36 to 42 times faster. So it is not the room's kernel alone. Not measured: the frame rate inside Dolly with it, and small kernels.

## Closed, 27 December

The printer writes ifs and loops since round/mojo (merged into the release branch 25 December, 4fb514827), and the release's catalog is built with it: the compiler's
image is of 26 December, 14:13, and in the images of cher, the house, enya, adele, gravity, every-byte, world, rise, Pi GPUI and the landing no kernel is a loop over
block numbers any more (`work/swarm/scratch-00/house/kernels.mjs`, 27 December). On this PC's card the room at 2560x1440 went from 20.7 to 0.77 ms and a window
composed at 1600x900 from 0.146 to 0.027 ms. What is left is a factor of 1.4 to 4 to native code in the deep hedger's fit (forward 35 to 9 ms, adjoint 129 to 63,
sums 15 to 11): measured once, its cause not looked for.
