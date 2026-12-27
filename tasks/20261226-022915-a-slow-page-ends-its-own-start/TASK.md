# A page that is slow for 10 seconds ends its own start

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: page,start,modules,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

26 December 2026, found by R2, written down by R1.

**Seen.** One start of about 25 in Chrome, image `machine`, 02:16, load about 72: "FATAL host provider http did not acknowledge initialization". The same
image started right before and in every other play. Output: work/swarm/scratch-R2/demos/played/machine-chromium.txt.

**In the code.** `startProvider` (host/modules.mjs, since fe9cac9ad): the Worker sends `host-ready` and gives the page 10 s to answer; then the start has failed
for good, also when the answer comes later. That the page's main thread had no processor for 10 s is R2's reading from the load, not traced.

**Who meets it.** A slow phone or a page busy with its own work; and any browser test on a loaded PC.

**Proposal** (page side, no image built again): no time limit here. The answer decides, and a page side that fails says so itself (`pending`'s reject).
A late start is said by the page's windows (site/windows.mjs). To check first: that a page side which throws in its handler for `host-ready` really reaches
that reject, since the limit is what ends such a start today.

**Done when** a page held for 15 s after `host-ready` still starts, in Chrome, Firefox and WebKit, and a page side that throws there still ends the start with its message.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
