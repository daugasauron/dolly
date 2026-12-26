# Keys typed on the loading screen are lost

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: next,page,cher,terminal,parked

Found 26 December 2026 by agent 01 while measuring Neovim in cher. Until the page is ready (`data-dolly-status`) every key a visitor types is
lost: on this PC under full load for the first 1.5 to 1.6 s in Firefox (three pages), 1.1 and 3.7 s in Chrome (two pages). The first command
then arrives without its beginning. From "ready" on every key arrives, also before cher's first picture; at the prompt 30 of 30 commands were
whole in each browser.

Wanted: the page keeps the keys it hears before "ready" and gives them to the kernel first, in order.
Not looked into: where in the page they go. How to see it: `work/swarm/needs/01-keys-on-the-loading-screen-are-lost.md`.

Decided 26 December: the next version, not the release being built. Every image's page would change just before the full test, for a loss of
one to four seconds while the screen still says it is loading.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
