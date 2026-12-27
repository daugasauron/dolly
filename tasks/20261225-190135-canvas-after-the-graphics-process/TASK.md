# After Chrome's graphics process ends, the page's canvas shows nothing more, though programs draw again

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: gpu,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What a person sees.** Chrome's graphics process ends (R1's case: house9, play 3, "GPU device lost: A valid external Instance reference no
longer exists"). cher and the house start again by themselves, `gpu@0` gives them a new device, and the page counts their pictures. The
screen stays plain dark grey (the box's own ground) until the page is loaded again. So the restart (cher dc4cf1a8b, the house) helps
only where the device goes and the graphics process stays, as when it is destroyed on purpose.

**Measured**, 25 December, Chrome on the card, one play each:

| | process ended | house ended | started again | 75 s later |
| --- | --- | --- | --- | --- |
| house10, 390x844 | 51 s | 54.3 s | 54.8 s | grey; 318 pictures counted after a press |
| house10, 1600x900 | 52 s | 53.8 s | 54.7 s | grey; 117 pictures counted after a press |

**Without Dolly the same** (`needs/01-canvas/canvas.mjs`, one run): a Worker draws on a canvas given to it with `transferControlToOffscreen`,
the process ends (`Browser.crashGpuProcess`), the Worker takes a new device.

| then it draws on | the screen | its animation frames in 3 s |
| --- | --- | --- |
| the same canvas, configured again | empty | 1 |
| the same, unconfigured first | empty | 1 |
| a new canvas, given to it anew | the new picture | 186 |

**Where.** `host/gpu/worker.mjs`, `configureCanvas`: the context is made once and configured again ("Firefox refuses a second getContext", which holds
for the same canvas). The canvas is made once, in `host/gpu/gpu.mjs`.

**Wanted.** On a lost device the page puts a new canvas in the box and sends it to the GPU Worker, which takes a new context from it. Page side
only, no image is rebuilt. Not tried in Dolly, nor in Firefox.

**Done when** the test ends Chrome's graphics process under a program that draws, starts another, and reads its colour from a screenshot of
the page, not from the count of pictures: that count went on here with nothing on the screen.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
