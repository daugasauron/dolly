# A Mojo program's first present is never seen

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: mojo,gpu,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Where: Mojo's runtime, `demos/mojo/Dollyfile-max`, `mojo_gpu_present` (line 911). Line 938 sends the picture (`send()`), line 941 only then asks
the page to show the program's frames (`dolly_gpu_show(&g, DOLLY_GPU_SHOW_NEWEST)`). The page shows an offscreen surface "from its next frame"
(`host/gpu/worker.mjs:435`, `showOffscreen`), as its contract says. So the first picture is drawn out of sight. `round-gpu-8` has the same order.
Neither tina (`Device.present` only calls it) nor the page is at fault.

Whom it meets: every Mojo program that presents to the page by itself. One that draws all the time loses one frame and nobody notices. One whose
second picture is late shows the terminal's black until then.

Seen: /world/ of build 1cdc6ed94, Chrome, no shader cache. The opening picture's work was sent at 5.07 s, the first own kernel was made at
5.45 s, and no canvas texture was taken for the opening (`scratch-10/land/start6.log`). In pictures taken each second (`scratch-10/land/st.png`,
another run) a cursor stands for 8 s, until all kernels are made.

Around it: /world/ presents its opening twice (`demos/world/main.mojo`).

A mend to try, not tried: ask to be shown before the first `send()`. The surface has to exist by then; whether the page then shows something
unfinished for a frame has to be looked at.

Not known: whether cher's start waits for this. It does only if cher's second picture comes late.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
