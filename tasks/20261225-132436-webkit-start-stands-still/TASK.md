# In WebKit about one start in 25 never gets past "creating wasm64 userspace kernel..."

- STATUS: CLOSED
- PRIORITY: 290
- TAGS: page,webkit,start,parked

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

**Two faults, measured 25 December, afternoon.**

1. *Refused memory.* The cause (R2, on a page without Dolly, 2 runs of each kind): WebKit keeps a shared memory for good if it was sent on a message port that nobody reads any more. The other Worker read it, or it was sent only after that Worker asked for it: 40 of 40 memories of 4 GB. The other Worker ended before reading, or the sender closed the port: 15, then refused.
   In Dolly the runtime's Worker sends the kernel's memory on such a port to every new process, to the grower and to the GPU's Worker before they read; a page left at that moment loses it until the browser ends. One loss is 16 GB of about 64, since WebKit grants our first request. Tabs left as soon as they were ready lost room several times in 20 starts; left 3 s later, none in 40.
   The mend, on `next/ask-for-memory` (from `round/unlock`): these Workers say that they read, and only then get the memory. Page side only, six files, no image rebuilt; one more message for each program's start, to be measured. Open: a thread's own memory, sent by the program's Worker, which cannot wait for a question.
   Ending the page inside first and removing the frame a second later is **not** a mend: 08's 20 windows had no refusal, but R2's two runs of 25 frames closed that way ended with 6 and 8 GB of about 61.

2. *A start or the whole page that stands.* About 1 in 130 starts at load 100; no processor time in any WebKit thread, all of them wait for each other inside WebKit; loading the page anew in that tab gets no answer. The way of closing does not touch it. Trial: a deadline on the grower's wait (`host/runtime/grower.mjs`), several hundred starts each way, tonight.

**What two standing processes have in common** (R2, 25 December, gdb's stacks of two starts on two runs; Playwright's WebKit has no symbols, so the roles are read from thread
names and from which frames repeat): the Worker that runs Dolly's runtime is inside a garbage collection and waits there for a lock; seven `HeapHelper` threads are in the
collection's marking and wait; the JIT's threads, and in one of the two the page's main thread, wait for a lock as well; the other Worker is in an ordinary wait. Nobody runs. That
points to WebKit's own collection, not to a wait of ours.
Against the deadline on the grower's wait as the mend: 08 saw the page hang once with an empty grower, which never waits. The three-way comparison tonight decides (today's
page, `next/ask-for-memory`, that with the deadline; 800 starts each).

**It does not take many starts** (08, five more browsers on the page as it is today): four ended with the refused memory (14th, 16th, 22nd and 30th window); in the fifth a start stood
at the 3rd window, the front page still answering, and a second try in the same page started. So the two faults are apart, and "Try again" is worth offering for a standing start.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
