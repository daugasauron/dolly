# A program's bitmap to the screen inside 4 ms: a BGRA image in whitney, one copy, measured with a stand-in for Ladybird's view

- STATUS: CLOSED
- PRIORITY: 651
- TAGS: whitney,aretha,ladybird,gpu,performance


## State (17 December 2026, 14:23)

Step 3 done on feature/cher-day (laneb-win 63568476b): an image has a format, RGBA (straight) or
BGRA_PREMULTIPLIED (aretha's draws.mojo), set when it is made (`Compositor.image(w, h, format)`;
`whitney_image_format(window, w, h, WHITNEY_BGRA_PREMULTIPLIED)`, whitney_image's callers unchanged).
The order changes only where the one kernel reads a source (compose.mojo: tina's `swap_red_blue` on
the loaded pixels; the format rides in the draw's kind word); a blit with alpha of a premultiplied
image is premultiplied over (tina's `over_premultiplied`); an opaque one is a copy. No pass over the
bitmap. Checked: aretha's operations (copied and over against a scalar reference) and devices (BGRA
images copied, scaled and over, equal on cuda and the CPU) natively, and both on the CPU in Dolly.
Steps 1-2 (the stand-in and its measurement) and 4-5 wait: the frontend (ladybird-ui-dolly) is the
real program, measured on it instead.

## State (17 December 2026, 09:40)

Not started. Step 3 of `work/fable-cher-plan/PLAN.md`; after
`tasks/20261217-003901-whitney-package` and `tasks/20261217-003101-feel-harness`. Only
`demos/whitney` and `demos/aretha`; no Ladybird build.

## Why

Ladybird's WebContent paints the view on the CPU into a shared bitmap, BGRA8 premultiplied, and
the frontend shows it whole at each `on_ready_to_paint` (upstream's UI/Gtk hands the whole bitmap
to a texture each time; there is no damage). A 1600x850 view is 5.4 MB a frame. Through whitney at
6bcaa1f17 that frame would be:

1. bytes swapped on the CPU, BGRA to aretha's RGBA (the design names this as the one new need);
2. `whitney_image_rows` -> `Compositor.write_rows`: copied into aretha's own image
   (`demos/aretha/aretha/compositor.mojo`);
3. at the draw, `_take_up` -> `write_image` -> libmojo-gpu's `upload`: 512 KiB a record, one
   gpu@0 packet of at most 1 MiB each (`demos/mojo/Dollyfile-max`, `CHUNK`), so about 11 packets,
   each a round trip through the kernel Worker, each copied program -> mailbox -> the GPU Worker's
   own copy -> `writeBuffer`;
4. then the path every whitney window takes (the app's dispatch, cher's copy and dispatch, the
   present).

This morning's trace of the SDL path, where cher sent about 140 MB/s of rows up the same way, had
the kernel Worker 26% in the GPU's dispatch: about 1.9 ms a megabyte, so about 10 ms for one
Ladybird frame before LibWeb has painted anything, against a budget of 4 ms (PLAN L1), and twice
that if cher draws two frames a refresh (PLAN P1). That is predicted, not measured: this task
measures it, with a program that stands in for Ladybird's view, and brings it inside the budget
before the browser is built on it.

## Steps

1. The stand-in, `demos/whitney/test/bitmap-window.c`, on `whitney.h`: a window that fills
   (`fill 1`), one image of its size, a BGRA premultiplied bitmap in its memory that it repaints
   whole each FRAME (bands of colour 40 px high, moved by the wheel's records: a page being
   scrolled), a one-line fill and text above it (the chrome), `whitney_blit` and
   `whitney_present` of the whole window. It prints, every 120 frames, the time of its paint, of
   `whitney_image_rows`, and of `whitney_present`, apart. Built in a session as c-window is.
2. Measure it as it is at 6bcaa1f17, with the swap done in the program: the harness's scroll
   scenario (N1 to N3), its own three times, `__dolly.gpu.stats` (`packets`, `packetBytes` per
   frame), and the kernel Worker's share in the GPU's dispatch from one trace. Write the table
   here. If the stack's share is inside 4 ms already, steps 4 and 5 are struck.
3. The BGRA image: an image has a format, set when it is made; `whitney.h` gains
   `whitney_image_format(window, width, height, format)` or a format argument (choose the one
   that leaves `whitney_image`'s callers unchanged), with `WHITNEY_RGBA` and
   `WHITNEY_BGRA_PREMULTIPLIED`. The order changes where the pixel is read for drawing: on the
   GPU in `aretha/gpu.mojo`'s kernel (a bit in the draw's words, a swizzle of the source), on the
   CPU in `cpu.blit` (a shuffle under `vectorize`). No pass over the bitmap for the order alone.
   An opaque blit of a premultiplied image needs nothing more; `alpha` set on one must say what
   it does (over, premultiplied) or fail, not draw wrong.
4. One copy: on the GPU's path `write_rows` sends the caller's rows up without keeping a copy of
   its own, where the image was made with a flag that says the caller repaints it (aretha keeps
   images to write them again when its pixels buffer grows, `_place_image`: such an image is
   asked from its owner by an all-damaged frame instead, or the buffer is sized at the image's
   making). Say in this task which, with its number.
5. The upload itself, inside `demos/`: the record's size against the packet's (two 512 KiB
   records a packet or one of the packet's size: fewer round trips for the same bytes), and
   rows only where they changed if the caller says (`whitney_image_rows` already takes a range:
   the frontend can pass WebContent's paint rectangle when LibWebView gives one; find out at the
   pinned commit whether `did_paint` carries it). Each tried alone, kept only if it measures.
6. If 4 ms cannot be reached inside `demos/`: write the remaining cost per megabyte and where it
   is (the mailbox copy, the GPU Worker's copy, `writeBuffer`, the round trips), and weigh, in
   this task, the core change that would remove it (a larger gpu@0 packet; the GPU Worker
   reading the rows from the program's own memory): what it rebuilds, why not outside, what it
   is batched with. Not built here.
7. Both paths stay equal: `demos/aretha/test/gpu.mojo`, `cpu.mojo`, `compositor.mojo` gain the
   BGRA image (the same pixels on both paths), natively in `work/mojo-native` where the logic
   allows.

## Verify

- The stand-in at 1600x850 under cher, quiet machine, Firefox and Chrome: from its bitmap painted
  to cher's present submitted at most 4 ms (its own print plus cher's report), before and after.
- The harness's scroll on it: N1 at least 99% and N2 with no gap of 3 R (its own paint is a
  memset-like loop, so it fits in a frame); N3 against the control.
- Bytes: one bitmap's bytes a frame shown, not two (`packetBytes` over page frames); kernel round
  trips per frame of the stand-in at most 8 plus the upload's, written down.
- aretha's tests on both paths; `c-window-browser`, `imgui-browser`, the Mojo terminal's test:
  10 of 10 alone in each browser.
- A browser test of the stand-in in `demos/whitney/test/` that asserts counts only (frames drawn
  against frames shown, a known colour of a band on the canvas after a wheel's notch, read as
  `surface-browser.mjs` reads a point), no time.

## Done when

The table before and after is here; the stack's share of a full-view bitmap frame is at most 4 ms
or step 6's weighing is written with its numbers; whitney.h has the BGRA image; the tests pass.

## Closed (18 December 2026, 18:59)

Not done: Ladybird's view reaches the screen through whitney without the BGRA path, and its 4 ms target was not measured.
