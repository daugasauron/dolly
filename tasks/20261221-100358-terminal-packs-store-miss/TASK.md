# A restore read the terminal's packs although the store should have kept them

- STATUS: CLOSED
- PRIORITY: 400
- TAGS: pack-store,display,0.1.12

## Finding (round 21d, 21 December 2026)

test/custom-session-browser.mjs (Chromium): after a session was saved on /system/rebuild/, its
restore requested the terminal package's three packs (display: 49ece03, 291bc8d, 0471eac), which
the display Worker side reads at every boot; the first such miss in 12 suites runs. Codex's audit:
none of system's 16-image build closure shares a display pack (no build forgets them); a no-store
Node probe of the real display Worker side requests exactly these three before any guest starts;
test/pack-store-browser.mjs:60-81 checks warm retention and a reopen with downloads refused, and
passes. Why this run's store lacked them is unknown (a keep not closed before navigation, a prune,
the browser's quota for a context that also holds a saved whole filesystem: unmeasured).

custom-session-browser now allows exactly the terminal's packs (fix/custom-session-terminal,
5b7963cae): its claim is that a restore loads no image.

## Done when

The cause of the miss is measured (each keep's close and each prune logged around a save and its
restore, repeated until it misses), and fixed if it is the store's.

## Codex's trace (21 December, about 10:30; no release action)

In the real pack-store.mjs over a serial simulated OPFS (results in
/home/daug/dev/auto/codex/audit/lab/session-overlay/probe.json): 3 requests cold; 0 warm after
forgetImages of system's closure; 3 with every pack still present when only the image record's
write fails at the restore's open (pack-store.mjs:60-66 falls back to noStore); 0 warm again.
Alternative causes, none measured in the browser yet: (1) the restore's store open or record
write failing, which reads every pack from the network although the store holds them; (2) a
keep's write or close failing silently (packedRecords awaits part.verified at :346, but write and
close failures are swallowed); (3) a transient read failure during prune dropping a live record.
The measurement should log the restore-time store open and record write besides keeps and prunes.

## Measured and closed (21 December 2026, 14:35): not a miss of the store

The pack store's every open, miss, keep, discard, prune and forget logged (temporary DEBUG lines,
reverted), custom-session in Chromium, and the restore page's pack requests with their initiator
stack from Chrome's Network.requestWillBeSent. On the restore the store held the terminal's three
packs: "open display 3 packs", no miss, no download from page/packaged-snapshot.mjs. The three
requests came after the restore's boot (2.5 s after it in the run that showed it, before boot()
returned in round 21d's), from keepRuntime (host/snapshot/offline.mjs:34-36): a save starts keeping
the site's runtime for offline use without waiting for it (host/snapshot/ui.mjs:170), fetching every
file dist/dolly-offline.json lists, the terminal's packs among them; when the page goes before it
ends, the cache never holds the list, and the restored page keeps the runtime again and fetches
them. Initiator: "script ?@snapshot/offline.mjs:36 < keepRuntime@snapshot/offline.mjs:34" for
49ece03, 291bc8d and 0471eac. Codex's alternatives (a failed open or record write, a swallowed keep,
a prune's failed read) did not occur in these runs.

So custom-session-browser's fix (5b7963cae: a restore may read the terminal's packs, which its
metadata names, and no other pack or snapshot) states the right thing: a restore loads no image.
Nothing to fix in the store; a runtime kept again after an interrupted keep downloads it again, which
is the cost of a keep that does not hold the page.
