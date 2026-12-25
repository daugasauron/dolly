# While one program's shaders are compiled, no program on the page draws

- STATUS: OPEN
- PRIORITY: 190
- TAGS: gpu

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Measured**, 25 December, `gorge` of tree-05y (9423), Chrome on the emulated phone (390x844, processor slowed 4 times), empty profile, no driver cache, load 68: from 17.5 to 63 s not one submission
reached the card (72 before, 72 after). One batch with some 70 pipelines was waiting for its slowest, 45 s. The log is `scratch-05/more/first-old.log`; the script `more/phone-first.sh`.

**Where.** `host/gpu/worker.mjs`: every request of every scope goes into one chain (`serial = serial.then(() => execute(...))`), and `execute` waits for the pipelines a batch creates (`compiled(batch)`).
That a second program waits as well is read from the code, not measured.

**What the engine did about it.** Its programs compile in less time now, and side by side in one batch. What stays: whoever makes a new world while one plays (the one behind the gate on a PC) stops the
picture for as long as the slowest pipeline takes, the first time a card sees it.

**Wanted.** One chain for each scope (`scope.busy` already allows a scope one request at a time), so that a program that compiles holds up only itself. Then a program can also have a helper process compile
the same WGSL first, and find it in the browser's cache. To be looked at: what two scopes share, such as the canvas and the window list.

**How to know it's done.** A browser test: one process draws a frame every display frame while another creates a pipeline that takes over a second; the first one's longest gap stays under 100 ms. Page side only,
no image is rebuilt.
