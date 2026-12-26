# On a phone the kernel's first request is for all the shared memory there is

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: phone,memory,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(R2, 25 December 2026; a note, nothing to change now)

**What we ask.** `kernelMemory` (`host/runtime/runtime.mjs`) first asks for a shared memory that may grow to 16 GiB. Where the browser refuses it, it asks for 4 GiB
(`scarceMemory`), and a threaded program is then held to 512 MiB. An embedding page can set both itself (`boot()`'s `memory`).

**What an iPhone gives, by our own notes, not measured by me:** `test/fixtures/ios-cage.js` and `page/process-worker.mjs` say WebKit on iOS keeps shared memories in one room of
16 GiB, less up to 0.25 GiB; on a desktop 64 GiB. So on an iPhone the first request should always be refused, and the kernel gets 4 GiB. The tests run WebKit so (`test/browser.mjs`).

**Where it is granted** (measured in Playwright's WebKit on this PC: 60 to 63 GiB of room), one tab's kernel takes 16 of them. That is why a page that was left with its memory kept cost so much:
four such pages and the room is gone. The mend for that is `next/ask-for-memory`; with it a page left gives all of it back.

**If the 4 GiB are refused too**, the page says "the browser refused the kernel 4096 MiB of shared memory" and does not start. On an iPhone that would be after about three kept memories, or with
four tabs of Dolly in one browser process. Neither was tried on a phone.

**Would asking for less first cost anything?**
- On an iPhone it would save one refused request. How long that takes is not measured.
- Where 16 GiB are granted, asking for 4 first would hold the kernel's files and buffers to 4 GiB, unless the page asked again for more: a memory's maximum cannot be raised later.
- Taking 4 GiB everywhere in WebKit would let more tabs live side by side, but the browser would have to be known by its name, or every browser would lose the 16.

**To measure on a phone before anyone decides:** how long the refused request takes, and how many tabs start side by side.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
