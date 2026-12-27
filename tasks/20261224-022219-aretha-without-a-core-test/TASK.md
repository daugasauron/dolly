# aretha@0 is a module of the core, and only a demo's tests hold its contract

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: audit,test,aretha,display,parked

## State
Found by reading, 24 December 2026, at main e9130c6ac (the code is 069e5a4c0's). Not run. Nothing is changed. The same on round/0.1.12.

## The finding
Every module that gives programs something has a browser test in `test/`: touch, clipboard, audio, microphone, display, input, gpu, html, console. `host/aretha` has none.
`git grep -nE "/dev/win|aretha" -- test` finds two lines: `test/dolly.artifacts.mjs:367`, that the header is in its package, and `test/amy-browser.mjs:320`, which says so: "cher's tests
(demos/cher) install it".

So `npm run test:core`, what `docs/development.md` asks after a kernel change, passes with `/dev/win` broken. cher's tests do cover much (`demos/cher/test/window.c`,
`spaces.c`), but through four managers in Mojo, and need the Mojo and tina packages built first. The rule that the core never depends on `demos/` holds in the code and not in
its proof.

Promises of `docs/display.md` and `aretha.h` for which no test was found, there or here: a second `wm` is refused, an unknown line is EINVAL, a `size` of 0 or over 65535,
changes merged until read, and that `scanout` ends when the window resizes. (Searched by reading and grep, not by running with faults.)

## Ways to reconcile
1. Recommended: `test/aretha-browser.mjs` with one C program compiled in the session, as `touch-browser.mjs` does it, that is both sides, since both are files: it opens `wm` and
   `new`, checks each line and record, and the refusals above, then a space. No display lease is needed but for `scanout`. No image is rebuilt. Then cher's `spaces.c` can keep
   to what is cher's.
2. Name cher's tests in `docs/development.md` beside `test:core` for a change of `host/aretha`. A line, but the slow way.

## Done when
A core test fails when `host/aretha/kernel.c` breaks one of the promises above.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
