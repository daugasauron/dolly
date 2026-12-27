# While one program's shaders are compiled, no program on the page draws

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: gpu,parked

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

**The mend, played on the frozen copies, 26 December (r1).** One chain of requests for each program (7c4c306ee) and one clock of empty submissions in place of one timer for every wait (9e7b72785); both are in
round/unlock. For the frozen copies, whose Worker is the one before 7c4c306ee, both together: `scratch-r1/cold/patch/clock/host/gpu/worker.mjs`, sha256 3b5f46731d91. House18, 1280x800, the same walk, a new browser
profile and an empty driver store, the first 30 s after the first picture; traced. **One play of this exact file so far**, the old page's second play directly after it, load about 30:

| | old page, play 1 | old page, play 2 | with this file, play 1 |
|---|---|---|---|
| right after the first picture | 3417 ms | 2267 ms | 283 ms |
| longest gap | 4150 ms | 4433 ms | 283 ms |
| gaps of 300 ms and more | 6 | 6 | 0 |
| middle picture during the drags | - | 17-83 ms | 33-50 ms |
| submissions to the card in the trace | - | 35786 | 9181 |

In the old page's two longest gaps one pipeline was being made nearly all the time (4.2 of 4.4 s, 1.2 of 1.4 s) and Chrome's graphics thread worked 0.2 to 0.3 s. With the file pipelines took up to 3.8 s and the picture went on.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
