# After an install that hangs is stopped with Ctrl+C, amy does nothing more until the page is reloaded

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: audit,packages,network,ux,parked

## State

Found by running, 24 December 2026, against the 0.1.12 candidate, in Chrome and in Firefox. Main 069e5a4c0 and round/0.1.12 (edf841846) have the same code. Nothing is changed in the repo. Run: `work/swarm/audit/scratch-A2/work/net2.mjs`, `net2-chromium.log`, `net2-firefox.log`.

20261224-031201 names two other ways `packages@0` stops, both by switching the module off. This one needs no switch, only a download that stands still.

## The finding

The server sent 100 KB of a pack and then nothing, with the connection open, as a phone between two networks or a bad proxy does.

| Step | Result, the same in both browsers |
| --- | --- |
| `amy install sqlite` | waits, with no word that nothing arrives |
| Ctrl+C after 8 s | the prompt comes back |
| the server answers again; `amy list` | hangs; the server is asked nothing |
| `amy install tree`, twice, the second a minute later | hangs |
| save, reload, `amy install tree` | works in under a second, and the work is there |

So nothing is lost, but nobody is told that a reload helps. A person who has not saved may close the tab. An agent in the sandbox can't reload at all.

**Cause** (read, and it fits the run). The kernel marks the request as cancelled and refuses a new one until the page writes `completed` (`packages_begin`, `host/packages/kernel.c`). The page writes it in the `finally` of `answer()` (`host/packages/transport.mjs`). On a cancel, `answer()` leaves only where it waits for the kernel to take a piece. Here it waits for its Worker's next answer (`ask`), and nothing races that against the cancel. The Worker's `fetch` of the page's own directory has no limit on waiting; for another directory it has one (`judgedFetch`, `host/packages/worker.mjs`).

How long it lasts: until the browser itself gives the connection up. It was still so 110 s after Ctrl+C.

## Ways to reconcile

1. **Recommended:** let `retirement` end the wait for the Worker too; the `finally` then ends the Worker, which ends its download, and writes `completed`. A few lines in `host/packages/transport.mjs`, page side only, so no image is rebuilt. Do it together with 20261224-031201, whose first point is about the same loop.
2. Also give the page's own directory the limit on waiting for the next bytes that other directories have, so an install that stands still ends by itself with an error. 20261224-024055 guesses the same limit is missing at a start.
3. Only the limit: mends it too, but late, and Ctrl+C still would not free amy at once.

## Done when

With a server that stops midway: Ctrl+C, then `amy install tree` works at once, in Chrome and Firefox.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
