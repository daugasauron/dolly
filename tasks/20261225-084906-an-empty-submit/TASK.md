# A Mojo program can end in "gpu@0: Invalid argument" when a batch fills up (25 December)

- STATUS: CLOSED
- PRIORITY: 185
- TAGS: mojo,gpu,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`demos/mojo/Dollyfile-max`, `submit()` in the WebGPU runtime (the same text on main):

    static void submit(void) {
      if (!encoded) return;
      room(8);                  /* a full batch is sent here, its own SUBMIT in it: encoded is false now */
      dolly_gpu_submit(&g);     /* ... and this one stands alone at the start of the next batch */

The page refuses it ("Dolly GPU: record 0 (opcode 13): No GPU commands to submit"), Mojo raises, the program ends. It takes a batch that is exactly full (1,048,568 bytes, or 1023 records) when something calls `submit()`: a buffer written while recorded work uses it, a release, a fill. That is rare, except where much is recorded without a present: new buffers (each is a fill, and each old one releases its cached bind groups) and then many kernels.

**Failing command** (world of 25 December, 08:14, commit ebd23d561, `sizes-browser.mjs`: another window size every 0.35 s): ended at the 30th size, after 13 s. The mechanism is read from the code, the message and the place agree with it; nobody has yet seen it with a mended runtime.

**The mend, by reading** (not tried): `room` always keeps 8 bytes and a record free for a SUBMIT, so `submit()` needs no `room(8)`. Rebuilds the Mojo runtime and every Mojo program. Whoever makes it: `demos/world/test/sizes-browser.mjs` with `send(picture)` taken out of `main.mojo` is the test.

**Around it, in a program**: `device.surface_handle(buffer)` sends what is recorded without waiting. world does so after a new size and after its large writes, so that no batch of kernels begins half full.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
