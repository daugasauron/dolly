# Packs are stored beside the start, not in its way

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: page,firefox,webkit,parked

Not in the release of 26 December 2026; candidate for the version after it. Branch `swarm/pack-store-beside` (page/pack-store.mjs
and its tests; rebuilds nothing). Its newest form waits at 32 MiB unwritten, 5 s at most without progress, and keeps every pack.

Measured by agent 10 on this PC, beside a running catalog build:

- Firefox, 24 starts each of Pi's image: median 3.4 s before, 2.8 s with it (the 64 MiB form); worst 5.3 and 4.5 s.
- WebKit, two pages starting over and over: 15 of 48 starts refused memory ("the browser refused the kernel 4096 MiB"), against
  1 of 48 with the old store; a tiny limit gave 11 of 48. The cause is unknown. This is why it was taken out.
- Starts of 14 to 30 s in Firefox, the reason for the work, never came again with marks on, so their cause is not proven. Opening
  the storage took 2.2 to 2.9 s in three slower starts.

Done when: WebKit refuses no more starts than with the old store, the cause of the refusals is known, and
test/pack-store-browser.mjs really exercises the writing in WebKit (today it only runs the case where the storage never opens).

Also seen: in Firefox the moving bar of a session's first, named save costs a running program pictures (240 of 240 down to 181 and
177); a compositor-only bar was no better.

To merge the branch again, first revert e5d59eb9f on round/unlock: git takes its commits as already merged otherwise.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
