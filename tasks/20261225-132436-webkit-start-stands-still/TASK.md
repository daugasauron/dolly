# In WebKit about one start in 25 never gets past "creating wasm64 userspace kernel..."

- STATUS: OPEN
- PRIORITY: 290
- TAGS: page,webkit,start

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(08, 25 December 2026; put together by the coordinator)

**Seen** in Playwright's WebKit on this PC, not in Safari on a phone: 40 windows of the landing page opened one after another and watched from outside, 25 of them through when this was written.

- Window 14 stood at the terminal's line "creating wasm64 userspace kernel...", status "loading", unchanged 60 s later. Two Workers were there, the runtime's and the one that grows memory; page and frame still answered.
- At window 25 the whole front page stopped answering.
- One of the two came with the front page's own request for the address, one without, so that is not the cause. Earlier 1 of 30 plain tabs did not start either.
- The landing page's windows test hung on it three times out of three, each time in another window.

**Why it matters.** Every browser on an iPhone has this engine, and every demo on the landing page opens this way.

**Owner of the cause**: R2, from 25 December 13:24. 08 keeps the share, and the sentence with "Try again" for such a window.

**All 40** (each window closed before the next): 37 ready, 3 not. One at "creating wasm64 userspace kernel..."; one froze the whole front page for over a minute, with one window alive and two Workers; one was refused its 4 GB of shared memory and said so ("It did not start.", "Try again"). All three between the 11th and the 15th window of one browser, none earlier. A guess, to be measured: shared memories or their Workers outlive the closed frames.
