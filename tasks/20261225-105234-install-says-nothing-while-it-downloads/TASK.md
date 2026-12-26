# An install says 0 for as long as it downloads (agent 01, measured by R2)

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: cher,amy,page,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Seen.** cher2, workspace 2, Ladybird (Chrome, this PC, two runs at load 43 and 46): "0 of 66 MB" at 2 s, "1 of 197 MB" at 4 s,
"197 of 197 MB" at 6 s and 8 s, the window after 8 to 9 s. cher3 counts to one size (49 MB) now, but still starts from 0 only once
the download is over. Here that takes seconds. On a line of 10 Mbit/s, 49 MB take about 40 s (computed, not tried), all at 0.

**Why (read, not tried).** `page/packaged-snapshot.mjs`, `packagedSystemSnapshot`: "Every pack matches its hash before the first chunk".
`host/packages/transport.mjs` passes on chunks of the merged image, so amy's `12.0/512.0 MB` counts unpacked bytes handed over after the
download. The check before use is right and should stay; only the count is missing.

**Wanted.** The compressed bytes that have come and the compressed size, for the request under way, while the packs are read. The metadata has
the sizes (`encodedByteLength`), and the Worker reads the bodies as streams.

**Ways**
1. Two more words in the mailbox of packages@0 (received, size), read by the kernel between chunks. Changes the contract and the kernel: a round.
2. The page shows the count itself (it has a corner for downloads). Page side only, but it is the page's line, not cher's or a terminal's.

**Done when** `amy install --progress ladybird-whitney` on a slowed line counts from the first second, in a terminal and in cher.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
