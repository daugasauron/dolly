# A demo's first frame is only cher's bar over black

- STATUS: OPEN
- PRIORITY: 170
- TAGS: cher,site

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What a visitor sees:** a card's window shows the demo's picture until the first frame on the graphics
  card (`site/windows.mjs`, `cover`). In Rise that frame is cher's bar with nothing below it: the picture
  goes and the window is black.
- **Seen:** R1, Rise on a PC through site-6, one play on a very busy PC (25 December): the picture went at
  16.0 s, the window was black under the bar until about 19 s.
- **Not the page's to mend:** it cannot tell a black frame that is meant from one that is not.
- **Decided by the coordinator:** the mend is the manager's. solo and cher show nothing until their first
  program has drawn, or until 3 s have passed. For 01, on `next/cher-after`, the version after this one.
- **Done when:** Rise's picture stays until the city or its console is there, and a program that never
  draws still leaves cher's bar after 3 s.
