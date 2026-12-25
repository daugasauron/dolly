# Every start waits for the browser's file store, and stands still when that is late

- STATUS: OPEN
- PRIORITY: 200
- TAGS: page,firefox,chrome

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- STATUS: OPEN
- PRIORITY: 200
- TAGS: page,firefox,chrome

25 December 2026, R1. A start keeps the packs it downloads in the browser's own file store (origin-private storage). The page asks for
no pack until that store has opened and has written a record (`openPackStore`, `page/pack-store.mjs`). Usually that takes 0.01 to 0.1 s;
now and then it takes seconds, and the page shows "loading precompiled userspace snapshot..." with nothing on the line. Every image that
starts from packs passes this step. On the PC, load 40 to 80.

### The two cases that decide

Desktop, first frame in seconds, first visit / second visit in the same browser. The store's opening was delayed on purpose. Line of 50 Mbit/s;
Firefox 162 on the PC, Chrome 156 in a phone's shape, slowed 4x. "Proposal" is the version below, tried in the test browser only.

| the store never opens (one start each) | today | proposal |
| --- | --- | --- |
| Firefox | never / never | 4.5 / 3.6 |
| Chrome | never / never | 5.6 / 3.4 |

No unhandled rejection. Nothing is kept then.

| second visit, all 12 packs (15.2 MB) kept, the HTTP cache without them (one start each) | downloaded again | first frame |
| --- | --- | --- |
| store 1 s late, Firefox | 7.1 MB | 4.0 |
| store 1 s late, Chrome | 6.8 MB | 4.9 |
| store 4 s late, Firefox | 15.2 MB | 5.2 |
| store 4 s late, Chrome | 15.2 MB | 5.1 |

That is what the proposal costs: at most what the line carries while the store is late, so little on a slow line, and all of a small image on a
fast one. With the packs in the HTTP cache, where the browser had them in every other second visit here, nothing was downloaded again.

### Proposal, page side only, no image built again

1. The start opens the store beside its work. If it is not open 0.3 s after the first pack is wanted, packs are asked from the network.
2. When it opens, the packs it holds and that have not begun to be read come from it, and their downloads stop. The one being read goes on.
3. Packs read before that are kept once it is open, after their digest, as today. Until then their compressed bytes are in memory, 64 MiB at
   most (today's bound for fetching ahead); a pack over that is not kept.
4. The record's writing and the packs' closing no longer hold the start; they are awaited together before the shared lock goes.
5. A store that fails or never opens holds nothing: the start goes on without it, and no rejection is left unhandled.

No check gets looser: a pack still counts only after its digest, a kept one is checked at every use. `docs/browser-boundary.md` stays as it is.

**Why 0.3 s.** In 21 starts of today's page from an empty store, the time from asking for the store to asking for the first pack was 0.01 to 0.11 s
in 15 and 0.48 to 4.9 s in 6 (all six Firefox with its profile on the disk). Nothing lay between. Nine of the 15 are Chrome in a private
context, which probably keeps the store in memory.

### All numbers

First frame in seconds, each start. "R3's" is point 4 alone.

| Firefox | today | R3's | proposal |
| --- | --- | --- | --- |
| as it is, first visit | 7.9, 9.5, 5.0 | 5.3, 5.1, 5.1 | 5.4, 7.3, 4.4 |
| as it is, second | 3.5, 3.8, 2.8 | 3.6, 2.8, 2.8 | 3.3, 3.3, 2.5 |
| 1 s late, first | 5.9, 5.3 | | 5.1, 4.9 |
| 1 s late, second | 4.1, 4.0 | | 2.9, 3.7 |
| 4 s late, first | 9.2, 9.1 | | 4.8, 5.0 |
| 4 s late, second | 6.6, 9.1 | | 3.2, 3.5 |
| 50 ms added to each fsync, first | 27.3, 17.9, 17.2 | 24.0, 17.1, 37.1 | 11.4, 4.2, 14.6 |
| the same, second | 4.5, 4.8, 7.1 | 3.6, 2.4, 7.6 | 4.3, 9.7, 2.6 |

| Chrome, slowed phone | today | R3's | proposal |
| --- | --- | --- | --- |
| as it is, first visit | 7.1, 6.2, 4.5 | 5.3, 6.2, 7.1 | 4.6, 6.3, 6.0 |
| as it is, second | 4.4, 3.9, 3.9 | 3.7, 3.8, 5.5 | 4.0, 4.5, 3.8 |
| 1 s late, first | 7.1, 9.5 | | 4.9, 7.3 |
| 1 s late, second | 4.9, 4.9 | | 4.6, never drew |
| 4 s late, first | 10.1, 11.9 | | 4.9, 5.1 |
| 4 s late, second | 7.5, 8.5 | | 4.2, 7.1 |

- With the store as it is, the versions do not differ beyond the noise. The gain is in the late cases.
- **Where the time goes in a late opening.** Firefox's slowest: `getDirectory` alone 4.3 s of 4.8. Another: `getDirectory` 0.5 s, then the
  directories' handles about 4 s. In neither was the page's Worker blocked or a processor used; with the profile in memory the step took 0.02 to
  0.03 s in three starts. So most likely the disk. R3's change alone does not reach this wait.
- Chrome was late once: `getDirectory` 5.7 s beyond the 1 s added, ordinary profile. 08 saw 7.6 s at the same place in one of two starts of
  /workspace/ (Chrome 138), without a trace of what the page waited for.
- **What the proposal leaves:** once the store is open, a pack's file is still made and written while the pack is read (`keeping`), which is the 11.4 and 14.6 s
  in the table. Writing every downloaded pack from memory after its digest would take that away too, and `keeping` with it; not tried.
- The 9.7 s of a second visit is not explained; the first visit's writing may still have been going on.

### Not part of this

- **A start that never drew.** Chrome, slowed phone, second visit, proposal, store 1 s late: no picture in 60 s, and the store had not even been asked
  for. Being repeated, today's page and the proposal in turns.
- **13 s between the runtime Worker and the memory's Worker**, once in 24 starts of the dominoes (04, Chrome on the PC, load 42 to 52). It lies before
  the store is used. Cause unknown. `work/swarm/scratch-04/domino/start-trace.mjs`.
- **8.2 s before the page's first own request** (01, Chrome on the slowed phone): most likely the first canvas call, mended in 66a588b9e.

### For whoever writes it

- The trial's code: `work/swarm/scratch-r1/walk/mkbundle.py` and `mktrial.py` make it from the served files; the comparison is `full.sh` with
  `visits.mjs`. A start runs the bundle `dist/dolly-runtime-worker.mjs`, not the files under `page/`.
- R5's `test/amy-ended-browser.mjs` (next/package-end) relies on the files staying at `dolly-packs/packs/SHA256`, on a pack counting as kept only when
  its file is closed at full size, and on the lock going with the Worker.
- Tests wanted: a store that opens late, one that never opens, a second visit that finds its packs in a late store, each by a delayed
  `getDirectory`, not by a slow disk.

### Version 0.1.12 against the same delays (R3, 26 December 07:07 to 07:15)

round/unlock's page at 1aaccbaba (the way of keeping of 0.1.11), Firefox, three runs, PC loaded, the store's opening delayed on purpose
(`scratch-R3/late-shipped.mjs`, output `late-shipped.txt`). `default` and the terminal over it, 6 packs. The packs' store alone was
delayed, in the runtime's Worker. Seconds to ready, runs 1, 2, 3.

| case | ended | seconds | packs downloaded |
| --- | --- | --- | --- |
| all kept, store not delayed | 3 of 3 | 1.0, 2.4, 1.0 | 0 |
| all kept, 1 s late (twice a run) | 6 of 6 | 1.9 to 3.0 | 0 |
| all kept, 4 s late (twice a run) | 6 of 6 | 5.0 to 6.4 | 0 |
| nothing kept, 1 s late | 3 of 3 | 2.4, 2.3, 3.1 | 6 |
| the next start, 1 s late | 3 of 3 | 2.2, 3.2, 2.8 | 0 |
| nothing kept, 4 s late | 3 of 3 | 4.7, 6.6, 6.2 | 6 |
| the next start, 4 s late | 3 of 3 | 4.8, 5.7, 6.0 | 0 |
| store never opens, all kept or nothing kept | 0 of 6, ended after 45 s by the test | | 0 |
| after each of those: loaded again, the store opens | 6 of 6 | 1.5 to 3.2 | 0 (all kept), 6 (nothing kept) |

So a late store costs only its waiting, nothing is downloaded twice, and a store that never opens holds the start for ever, as in 0.1.11.
Loading again helps if the store opens then; whether a real browser's does, nobody has seen: a store that never opens was only ever forced.
Not run in Chrome here (R1's "never / never" above is both browsers).

**A late store seen without forcing, 26 December, Firefox, profile on the disk, PC loaded** (R4's look at Godot's GPU test,
`tree-record/build/look-godot-gpu-browser.log`): asked by the page between 15 and 20 s after it opened, `getDirectory()` had not answered
in 5 s; at 30 s it answered. Longer than the 4.9 s known before. The page asked, not the runtime's Worker. The start text moved only between
45 and 61 s, so the store alone does not explain that wait. Ready between 120 and 135 s.
The run before it (07:21, load 76) was not ready in 300 s and kept neither text nor picture: whether its store never opened is not known.

**Ten starts of Godot's page in Firefox with the recorder** (R4, 26 December before 07:45, profile on the disk, disk 85 to 95 % busy, load 40 to
67; `scratch-R4/ff-start.mjs`, `tree-record/build/ff-start-1..10.log`): 10 of 10 ready, after 54 to 110 s. At 10 looks, in 5 of the runs, the
page's opening and listing of the store together gave no answer in 4 s; every run was ready afterwards. No lock was pending at any look. The
start text stood still for 30 s at most. So no store that stays shut was seen; the red of 07:21 (not ready in 300 s) stays unexplained.

**Ten first openings of a small page in Firefox** (R2, 26 December before 07:47, record `scratch-R3/slow-first-r2-0747.txt`; packed site 9453,
dominoes, a new profile on the busy disk each time, load 48 to 66; unforced). "Store" is the time of a `getDirectory()` which the front page
made in the same opening, not the start's own.

| Opening | First picture | Store |
|---|---|---|
| 1 | 5.3 s | 3.1 s |
| 2 | 60.5 s | 24.8 s |
| 3 | 2.8 s | 0.03 s |
| 4 | 12.8 s | 0.07 s |
| 5 | 2.7 s | 0.03 s |
| 6 | 2.7 s | 0.03 s |
| 7 | 7.9 s | 0.05 s |
| 8 | 2.9 s | 0.06 s |
| 9 | 2.2 s | 0.04 s |
| 10 | 6.3 s | 0.02 s |

Opening 2 stood at "loading precompiled userspace snapshot..." from 2.2 to 52.4 s, before the first byte of a pack; opening 4 from 2.1 to 11.3 s,
although `getDirectory()` had answered quickly. The steps inside the start's own opening of the store (directories, lock, records) were not timed,
so which of them waited isn't known. All ten started. (An earlier wording said the profiles were in
memory; R2 corrected that. Whether a profile in memory can be late too isn't known; he repeats the ten that way.)

The same ten with the profile really in memory (`scratch-R2/demos/played/slow-first-memory.txt`, 08:08, load 49 to 55): 2.3, 2.2, 2.2, 2.3, 2.2, 2.2, 2.2, 8.7,
2.2 and 1.7 s, `getDirectory()` 8 to 43 ms. By R2's reading the one of 8.7 s was slow at every step of the page and did not stand at the store. So the
standstill was seen only with the profile on the busy disk.

**The small mend stands: `next/late-store-small` 811bf6e1c** (R3, 26 December 08:28), on round/unlock 7cb3895e6, not merged; the candidate for this version if the ten openings
on the quiet PC call for one.
- A start waits 1 s for the store to open, then downloads. Packs asked for before the store opens are not kept on that visit; from then on it is used as today. A
  pack whose three downloads failed (no network) waits up to 60 s for the kept copy.
- Not covered: once the store is open, a start still waits without a limit for each look into it and each write.
- `test/pack-store-browser.mjs` with a store 3 s late, one that never opens, and a saved session opened from a late one while the server refuses every pack: Firefox 10
  of 10, Chrome 3 of 3, WebKit once (the store that never opens alone). 548 source tests.
- On the page without the mend two of the four new source tests never end (the late store, the one that never opens); the first visit and the start without a network pass there too.
- Memory was not measured. The code that keeps packs is unchanged.
