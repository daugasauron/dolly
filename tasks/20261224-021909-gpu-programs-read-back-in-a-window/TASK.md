# A gpu@0 program in a cher window reads every frame back, though windows can take a GPU buffer

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,gpu,sdl2,cher,performance,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
There are two ways for a frame drawn on the graphics card to reach a window, and the second does not serve the programs that need it.

- libdolly-gpu's: a program that defines `dolly_gpu_window_frame` gets an offscreen surface; after each batch that presents, the frame is read back in
  pieces of 256 KiB into a private buffer (`host/gpu/client.c:58-82`), and SDL blits it into its window surface, which is written into the window's
  frame file (`demos/sdl2/SDL_dollyvideo.c:653-670`). Then cher uploads it to the card again.
- aretha@0's: `surface HANDLE` in the window's ctl, and the manager imports that buffer with no copy (`host/aretha/aretha.h:11`, gpu@0's IMPORT).
  Only Mojo's runtime makes such a handle: `mojo_gpu_surface_handle`, `scope << 32 | buffer` (`demos/mojo/Dollyfile-max:951`), used by
  `tina/shown.mojo:70`. libdolly-gpu has no call for it (`host/gpu/gpu.h`), and no C, C++ or Rust program sends `surface`.

So whitney's programs keep their pixels on the card and every SDL program on gpu@0 (Xonotic, 0 A.D., gpu-window, and what the X11 cut moves
to cher) goes card, reply, private buffer, SDL surface, frame file, card. A 1920 by 1080 frame is 8.3 MB: at the 0.87 GB/s measured for reading back in
Chrome (task 20261224-020028) about 9.5 ms of the 16.7, before the three copies; in Firefox about 10 to 17 ms. That is arithmetic from
that measurement, not a run. The way round it for X, `dolly_gpu_window_covers` with SHOW, answers for X11 windows alone.

The task that made surfaces (20261215-132928, done) names SDL's software renderer as staying on the file; it does not speak of gpu@0 programs.
The task to take X11 out (20261224-020035) moves ten SDL packages to cher and does not count this.

## Ways to reconcile
1. Recommended: libdolly-gpu copies the offscreen frame into one of two storage buffers (COPY_TEXTURE_TO_BUFFER exists, `gpu-abi.h:65`) in the
   batch that presents, and hands the window the handle in place of pixels; SDL's driver writes `surface HANDLE` once a size, `damage` a frame,
   and waits for FRAME. The read-back stays for a page without the import. To settle: the buffer's row stride (256-byte multiples) and BGRA order
   against what IMPORT takes (RGBA words, no stride). libdolly-gpu is a package (`Dollyfile-libdolly-gpu`), not in the seed: it, sdl2
   and their users rebuild, not every image.
2. IMPORT of a texture as well as a buffer: no copy at all, but it widens gpu@0's contract and the page's checks.

## Done when
`gpu-window` under cher at 1920 by 1080 presents without a READ (count the opcodes), and its frame time is within 2 ms of the same on the page.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
