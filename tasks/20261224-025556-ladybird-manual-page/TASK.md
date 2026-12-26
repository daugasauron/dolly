# Ladybird on whitney waits for Qt and a second whole browser in every build, to copy one manual page

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,ladybird,x11,parked

## State
Found by reading, 24 December 2026, at main cb0343a03 (code of round/0.1.12, edf841846). Times from that round's build logs. Nothing is changed.

## The finding
`demos/ladybird/Dollyfile-ladybird-whitney:121` copies `/usr/share/man/cat1/ladybird.1` out of the package `ladybird`, the browser with the Qt front end. That page is what
`ladybird --help` prints (`Dollyfile-ladybird:115`). The recipe says why: the whitney program needs `aretha@0`, which a build does not enable, so it cannot print the page itself.

So a package that takes 315 seconds, on libraries it has from `ladybird-libs`, also needs:
- `ladybird`: 3,489 seconds;
- `qtbase`: 1,011 seconds, with `libxkbcommon` and `xcb-util` of X.

Any change to these rebuilds `ladybird-whitney`, `cher-session`, `cher` and `cher-cpu` too. While the X desktop and the image `ladybird-browser` exist, the Qt browser is built anyway, so today the cost
is the waiting and the needless rebuilds. Once they go, this one line would keep 75 minutes of building alive (sum, of 1,563).

## Ways to reconcile
1. Recommended: write the page in the whitney recipe as a `FILE`, as `cher-apps` does for `tabs.1`. The text goes stale when an option changes; a check in the browser test compares it with `ladybird --help`. Rebuilds `ladybird-whitney` and the three cher images.
2. Then `ladybird-browser` starts the whitney build under `solo`, and the Qt package goes with the X desktop (20261224-020035).

## Done when
`ladybird-whitney` no longer lists `ladybird` among its artifacts in `dist/dolly-images.json`, and `man ladybird` still prints the options.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
