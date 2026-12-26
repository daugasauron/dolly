# The supervisor's bound of 56 processes does not hold against the kernel

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: audit,boundary,security

## State
Found by running the supervisor in Node with a fake kernel and fake Workers, 24 December 2026, at main 53bd3e93a; the file is the same on round/0.1.12. Nothing is changed. No way out of the sandbox: it costs the user's tab, perhaps the browser, its memory. Not tried in a browser.

## The finding
`page/process-supervisor.mjs:27` calls its limits "Trusted bounds on concurrent process Workers, independent of kernel records". They are asked in two places only: the page's own spawn (`:319`) and a program's SPAWN call (`:889`).
A process the kernel announces goes another way: `#serviceEvents` (`:368`), `#announced` (`:381`), `#launchPending`, `#start`. No count and no budget there.
A kernel that announced 500 processes got 500 Workers. AGENTS.md has the kernel in the attacker's hands, so the bound is the kernel's word after all.
Threads are bounded for the page as a whole (384, `docs/browser-boundary.md:57`); that document names no bound for processes, and `pageWorker` in `host/runtime/runtime.mjs` has none either.

## Ways to reconcile
Recommended: `#announced` fails a process that would be the 57th, as a refused launch fails one (its stderr, status 126). An honest kernel never meets it, since its SPAWN was admitted under the same count. Two lines in the supervisor, page side: no image is rebuilt. A line in `docs/browser-boundary.md`.
- The bound in `pageWorker`, which the page holds: also covers threads and modules' Workers, but needs one number for all three.

## Done when
With a kernel that announces 500 processes the supervisor makes 56 Workers (the fixture is in `work/swarm/audit/scratch-A5/tests/process-supervisor.test.mjs`), and the comment is true.

Closed, 27 December 2026. In the release: c6b14ab4a. A kernel that announces 500 processes gets 56 Workers; the test fails without the bound.
