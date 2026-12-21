# A restore read the terminal's packs although the store should have kept them

- STATUS: OPEN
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
