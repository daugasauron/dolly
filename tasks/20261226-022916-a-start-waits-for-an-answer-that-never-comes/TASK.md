# In WebKit a start now and then waits for an answer that never comes, with nothing locked

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: page,webkit,start,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

26 December 2026, R1. Seen only in Playwright's WebKit (build webkit-2359, WPE) on Linux on this PC, not in Safari and not on a phone.

**Cause not found.** Openings of two frames each, one browser at a time, a new one every 8 openings, late = not ready after 30 s, load 52 to 92, 26 December 01:35 to 02:28:

| image `default` | openings | late | WebKit's collections | this kind | no stacks | refused its memory |
| --- | --- | --- | --- | --- | --- | --- |
| behind the WebGPU notice (`needs-webgpu.mjs`) | 225 | 9 | 6 | 2 | 1 | 5 |
| without it | 150 | 7 | 5 | 2 | 0 | 3 |

A third turn without the notice was stopped at 02:31 on the coordinator's word, not counted above: at least 22 openings, none late, 2 refused their memory (the loop writes only misses, so the exact number is not known).

It comes with and without the notice, at the same place, and with it only after the notice was gone. Each time the other frame of the same page was ready and the page answered.

**Not the known stop.** In tasks/20261225-132436-webkit-start-stands-still a heap of the process collects garbage and waits for a lock for good, mostly two or three heaps at once
(r1-webkit-a-collection-waits-for-ever.md). Here no thread waits for a lock and none collects; the runtime's Worker is idle in its event loop.

| | terminal's last line | what the start awaits there |
| --- | --- | --- |
| opening 5, 01:46 | `loading userspace: 0 / 7 MiB` | the first bytes came less than 1 MiB before; then the next chunk, a pack's digest, its write to or closing in the file store, or the next pack |
| with the notice, opening 27, 02:22 | `loading userspace: 3 / 7 MiB` | as in the first row |
| with the notice, opening 51, 02:25 | `loading userspace: 0 / 7 MiB` | as in the first row |
| opening 45, 02:13 | `loading precompiled userspace snapshot...` | the file store's opening (`openPackStore`), or the first pack's first bytes |

All four lie in `streamPackagedSystemSnapshot` (page/packaged-snapshot.mjs, called in page/runtime-worker.mjs). Which of these answers was missing is **not known**: the stacks show an
idle Worker, not what it awaits. Every image that starts from packs passes here.

**Not the file store's writes** (26 December 03:49, scratch-r1/stall/store.mjs): in Playwright's WebKit `navigator.storage.getDirectory()` is refused
in a Worker, so `openPackStore` gives `noStore` and no pack is written or read there. What is left for the stops within `loading userspace: N`
is the network's next bytes, gunzip, the digest or the kernel's write; for opening 45 also a refusal that did not come. An iPhone has a store, so there
the store can add its own.

**Two more, with the `releaseLock()` mend in:** R4's loop, rounds 13 and 17 of 25, both world; no collection, no lock (r1-webkit-stacks/r4b-mend-1.2263301.gdb,
r4c-mend-1.2309928.gdb). The page's last line was 123 / 126 MiB both times. It is written at most once a second, so the open step lies there or shortly after it.
Whether the mend has a part in it is not known: in 25 rounds without it none was shown to be of this kind (one of its five stops was not shown).
**The network is open as the missing answer.** In round 17 the browser's connections had been quiet for 40 s. Their 36.7 MB also hold the page's other files and
the earlier demos of the same browser, so they don't show that world's packs (34.0 MB) had all come.

**Not the cause, by the source:** WebKit's bug 322545 (mended 27 August) holds fetched bytes back while the reader is busy, but `didSucceed` hands them over when the download ends.

**World's real start with marks** (`r1-webkit-stacks/world.mjs`, `world.log`, 26 December 04:05 to 04:21; from the front page, with and without the mend in turn): this
kind did not show in 82 starts. With the mend 42 of 42 were ready; without it 36 of 40, and the 4 that stood belong to the other file. So which answer is missing is
still not known, and 42 starts don't exclude it: R4's loop had it in 2 of 25 starts of world, there after three other demos in the same browser page.
`packs.mjs` (scratch-r1/stall), the packs alone without the kernel: 48 readings each way, none stopped; that doesn't show the fault is absent either.

**Earlier suspicion, now weaker:** the browser's file store. r1-a-start-waits-for-the-browsers-file-store.md has it late in Chrome and Firefox, and its mend, `next/late-store`
(not merged), no longer waits for it. If that is the cause, these stops go with it.
The mend 716d0358f (`releaseLock()`) is not for this kind: here nothing is locked.

**Which awaits have no end** (R3, reading round/unlock's page/packaged-snapshot.mjs). That a start stands on them for ever is ours, whoever owes the answer:
- The file store: `openPackStore`, `store.kept`, `store.keeping`, `part.verified()`. `next/late-store` takes the start off all of them.
- The download: `fetchRequest(url, init)` and `read()` in `downloadedPack`; one that goes silent is never asked for again. Mended in round/next-core (`steadyFetch`).
- Not ours to end: gunzip, the digest, the kernel's write.

Opening 45 fits the store's opening or the first pack's fetch, the other three any of them. Both mends wait for the next core round.

**Who owes the answer** (by the code; which one it was is not known): the browser. Either its file store (opening it, or the write or
closing of a pack's file) or its network (a pack's head or next bytes). The Worker waits without a limit, so nothing of ours ends it.

**What the visitor sees** (by the code of site/windows.mjs, not played):
- A window with a card's picture: "Still loading X" after 15 s, and that for ever; no button. Closing and opening the window starts it anew.
- A window with a demo's own picture: the same line, and "Try again" after 120 s.
- An image in a tab of its own: its last line, `loading userspace: 3 / 7 MiB`, and no word more. Loading the page again starts it anew.
- "Its start stands still." does not come: `stands()` looks only for the kernel's line.

**On the page's side, rebuilding nothing:**
1. Small: `bridge()` gets the button `cover()` already has, "Try again" after 120 s. One line; it judges nothing, so a slow connection loses
   nothing unless the visitor presses. Covers windows only, not a tab of its own. To be proven with a start held at a pack, in three browsers.
2. Not small: a start that ends or asks again by itself. That is `next/late-store` and `steadyFetch` (next core round). A limit in the
   window that calls a silent start dead would call a slow phone's start dead too.

**Next.**
1. Marks at each of these awaits: `world.mjs` has them. Next time with dominoes, machine and forest opened before world, as in R4's loop.
2. The same count with round/next-core and `next/late-store` together (late-store alone tells only about the store).

**Done when** the await is named, and mended or shown to be WebKit's, with a count of at least 300 openings each way.

Stacks: r1-webkit-stacks/ beside this file (`.txt`: one line per thread). Log of all openings: work/swarm/scratch-r1/stall/queue2.log.

**A stopped download runs on in Firefox behind the site's service worker** (R3, 26 December; for the next version, with `steadyFetch`). `coi-serviceworker.js`
answers a page's downloads once a session was saved, and on hosts that send no isolation headers. When the page stops such a download after its
answer has begun, Firefox leaves the connection to the server open: in 4 of 4 starts with the worker the test's server saw no close within 30 s, in 4 of 4
without it the start went on (`scratch-R3/late-worker.txt`). Chrome closed all three it stopped, in its one run.
- What it means: a download that is stopped, or given up and asked for again by `steadyFetch`, still uses the visitor's network and one of the
  browser's connections. How many bytes run on was not measured.
- To try: whether the worker can end its own `fetch` when the page stops (the request's `signal`, or a body it passes on itself whose `cancel`
  ends the fetch). Done when the server sees the close behind the worker in Firefox, ten of ten.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
