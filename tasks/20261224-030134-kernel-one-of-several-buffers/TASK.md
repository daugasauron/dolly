# A kernel that reads one of several buffers by an `if` isn't compiled for WebGPU

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: mojo,gpu,compiler,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** `time-block` keeps a film in four buffers, since one binding may be limited to 128 MB. A pixel lies in one of them: `if part == 0: word = a[i] elif part == 1: word = b[i] …`.
On this PC it compiles and runs. In Dolly the compiler makes one read of the four, through a pointer that is any of them, and then refuses it: WebGPU has no such pointer.

**Measured** (24 December)
- In Dolly, `npm run image -- time-block` ends with status 1 after 80 s: `WebGPU kernel 'glass …': a pointer must index one buffer parameter: %570 = getelementptr inbounds [4 x i8], ptr %.sink, i32 %565`. The name of the
  value (`.sink`) says which step made it; no line of the program is named, in 3,000 characters of the kernel's type.
- Gone round by reading all four each time, three of them at 0, and adding: the same picture to the byte, at 1.46 times the card's time. Natively, RTX 5070, 1920x1080, 118 million pixels of film, no exclusive use of the card:
  2,115 microseconds a sample with the `if`, 3,095 without.

**Where.** `demos/mojo/target/patches/compiler.patch:459` (the check). The `if` is legal Mojo and becomes such a pointer only in LLVM's simplification of branches (its sinking of like reads into the common end).

**What it would unlock.** Data larger than a binding, split over buffers: films, volumes, maps, a model's layers. Today each such program finds this only in Dolly, after a minute, without a line.

**Ways to do it**
1. Not to sink reads and writes of different buffers when compiling for WebGPU (the pass has a switch for sinking common code). In the compiler's package, no seed, no contract. Its cost to other kernels is unknown.
2. To undo it before the check: a read through a phi or select of buffers becomes a branch with a read in each arm. More code in the patch, but it helps whatever pass makes such a pointer.
3. At least to say the kernel's name without its types, and the program's line.

**How to know it's done.** A kernel of twenty lines with that `if` over four buffers compiles in Dolly and gives what it gives natively; `time-block` with `part_of` (glass.mojo) taken out builds.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
