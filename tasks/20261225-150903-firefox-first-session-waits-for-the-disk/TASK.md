# A first session built in the page waits for thousands of fsyncs in Firefox

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: firefox,test,page,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- STATUS: OPEN
- PRIORITY: 200
- TAGS: page,test,firefox

25 December 2026, R5. One of four runs of sdl-cher in Firefox on the merged page never opened its first
session in 180 s (13:56 to 14:00, `work/swarm/tree-record/build/demo-noted-sdlcher-1.log`; nothing of its
page was saved).

### What was found

The session is `/custom/rebuild/`: the page reads 20 packages (37 packs), puts each together and builds an
image of them. Firefox makes every file of origin-private storage in transactions of its own, three fsyncs
each, one after another, and the page waits for them. Counted with a library that notes each fsync
(`work/swarm/scratch-r5/fsync-log.c`, `open-hang.mjs`), on `tree-r5before`, whose page files for this are
those of the merged page:

| profile | fsyncs | in fsync, s | open after, s |
| --- | --- | --- | --- |
| on the disk, 5 starts | 2,242 to 2,253 | 4 to 36 | 28 to 43 |
| in /dev/shm, 2 starts | 2,253 | 0 | 22, 24 |
| on the disk, 50 ms added to each fsync, 1 start | | | not open after 180, still reading packages |
| on the disk, 1 s added to each fsync, 1 start | | | not open after 180 |

Load 45 to 52. A slowed start shows "loading", no error, and a build log that creeps, a line in
several seconds; it would end the test as the red run ended, by its 180 s.

**The red run was most likely the disk: an inference.** R4's ten runs in each browser from 14:52 to 15:23, load
43 to 105 and the profile still on the disk, were all green. What speaks for it: from 13:58:00 to 14:01:00 the disk's writes
waited 71 to 278 ms, and for a minute and a half of that it did 5 to 8 flushes a second (50 to 90 in much of the
green runs' time). At 8 a second 2,242 fsyncs take 280 s. The flushes could also be few because Firefox had
stopped for another reason; that is not excluded.

With the profile in memory no start stood: five times two tabs at once (39 to 65 s, load 65 to 75) and fifteen
alone (23 to 27 s), on edf841846, the page before the merge. On the merged page only R4's ten runs speak.

Two other starts of that kind stood for 180 s this week and named no cause: `scratch-r1/r56.log` (Firefox) and
`scratch-03/pop-two.log`. Not looked into further.

### What is done, on `next/builds-keep-no-packs` (from round/next-core)

1. bddf8ee7b, tests only: the demos' headless Firefox has its profile in memory, as test/browser.mjs has had
   since 22 December; the demos' own launch had been left out. sdl-cher in Firefox: 54 and 52 s at load 61 to 63,
   98 to 121 s before (other runs, other load). Costs up to 700 MB of the boxes' memory for each running Firefox.
   The installed Firefox, in a window, still has its profile on the disk.
2. The page (e09b5fa30, mended by 56044d449 after R3 read it): a build no longer writes the packs it downloads to
   the pack store, only to remove them once the image cache holds the images. It keeps those that several of the
   images it reads share: keeping none downloads each once for every image that names it (system's rebuild 69 MB in
   place of 41, R3; tried and dropped before, tasks/20261105-173500-image-store-twice). Measured with e09b5fa30, which
   keeps none; this session's images share none. In turns, the profile on the disk:

| | fsyncs | open after, s |
| --- | --- | --- |
| before | 2,242, 2,253, 2,242 | 43, 28, 40 |
| after | 874, 873, 879 | 29, 23, 26 |

   With 50 ms added to each fsync it opens between 90 and 180 s, where the page before does not in 180.

   Chrome: 21, 22, 22 s before, 20, 22, 31 s after: no gain. No image is rebuilt.

   Green on round/unlock's images (aa9e1315c with bddf8ee7b and e09b5fa30, tree-r5ff), once in each browser: pack-store,
   pack-retry, custom-session, image-network, image-input, sdl-cher; the unit tests packaged-snapshot and
   snapshot-packs. The mended form 56044d449 (25 December, 15:41 to 15:52): image-browser, pack-store and custom-session green once each in Chrome and Firefox; 874, 876, 877 fsyncs a start against 2,243, 2,254, 2,238; ready after 27.7, 29.2, 29.7 s against 32.9, 27.1, 32.7 s, in turns at load 55 to 63: with the disk quiet the gain in time is small, one of three pairs went the other way. Not run on round/next-core's own images.

### Left

- A person's Firefox on a slow or busy disk still waits for 875 fsyncs, and the page says nothing meanwhile. An
  image the image cache cannot hold (no room) is now downloaded again by the next build, where its packs were
  kept before.
- Read in the code, not tried: nothing on the way to "ready" has a deadline. A download the server accepts and
  never answers leaves the page at "loading" for good.

### R3's reading of 56044d449 (25 December, 16:50)
No wrong bytes and no looser check found; left out of this round, since the gain in time is not shown: on a quiet disk it lies within the scatter.

- **One thing gets worse.** Where the image cache cannot hold an image (a full quota), only its shared packs stay in the browser, and the next session downloads the rest again. Before, all of them could stay.
- **One small waste.** A pack counts as shared too when the other image already comes from the image cache; it is then written and never read.
- **What decides it**, once the round's builds are over (the load would slow them): Firefox's first session, three times each way in turns, with a steady write load on the disk; with it the greatest size of the build's
  browser profile, before and after. Several seconds saved: next version. If not, the task is closed with its numbers.

### Seen in the round, 25 December, 19:17 to 19:21 (R4's runs; fits, not proven)

cher-gpu in the installed Firefox on the card, three at a time, each a first visit with a fresh profile on the disk: all
three passed their 180 s limit. Two stood after "reusing published imgui-whitney artifact", where the next image is
ladybird-whitney, 197 MB, the session's largest. The third was slow all the way: it had restored its system when it was
cut off. The disk's io pressure was 45 % ("some") and 5 % ("full") over five minutes; no write rate is known. The same
test took 103 to 150 s three at a time at 19:10 to 19:18, and 44 to 74 s alone.
Logs: `work/swarm/scratch-R4/ffgpu/{a,b,c}-tree-cher-cher-gpu-browser-5.log`. R4 repeats it once with the profile in memory.

### R1's store proposal comes first (25 December, evening)

R1 lets the reading go on while the packs' files are closed beside it. Measured by R1, Firefox with 50 ms added to each
disk sync, first visit: today's page drew after 27.3 and 17.9 s, R1's version after 11.4 s (one start). That is the same
wait 56044d449 is about. So measure 56044d449 on top of R1's change, not on today's page; if little is left to gain, close it.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
