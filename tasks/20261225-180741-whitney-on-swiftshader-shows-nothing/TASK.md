# On swiftshader whitney shows nothing: Chrome loses the device after two frames

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: gpu,cher,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** Test `whitney_image_surface` without a graphics card, in headless Chrome with `webgpu: true` (`--disable-gpu --enable-unsafe-webgpu`, adapter "google swiftshader", `isFallbackAdapter`).

**Measured** (25 December, 17:59 and 18:06, the system image of `scratch-02/rise-11` with the packages max and whitney, in `work/swarm/box`, load 60 to 90; twice, the same both times). `solo` and `demos/whitney/test/c-window.c`, whitney alone:

- the page's console: `Dolly GPU: GPU device lost: Device was destroyed.`
- `__dolly.gpu.stats`: 12 packets, 1,364,848 bytes, 2 frames, 13 dispatches, 0 presents, 14,225,200 bytes allocated
- the page is black 5 and 20 seconds after the start; `#gpu-display` stays hidden

A program that shows another's surface (`surface.c`) didn't show its first colour in 60 seconds there either. On the card (nvidia) that program is green, four runs of four.

**Where.** The message is posted by `host/gpu/worker.mjs` (`created.lost.then`, line 323). A search for `destroy()` in `host/gpu/*.mjs` finds buffers only, no device.

**Not known.** Why Chrome loses the device; whether the box's memory or the load plays a part; whether c-window was still running then (its exit status could not be read); whether it is also so outside the box or on images of round/unlock. One run each of those would tell.

**What it means.** whitney's own test doesn't see it: it sets no `webgpu`, so whitney draws on the CPU there. A visitor whose browser gives a software adapter may get a black page from a whitney program. That is an inference, not seen with a visitor's browser.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
