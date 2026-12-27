# Two programs that exec the same large module at once leave a Worker behind for ever

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: page,process,memory,0.1.11,parked

Found by Codex (22 December, ca6ac9516, Chromium): two exec callers of one 96 MB compiler at the same
time; both end well, and after the cache's 5 s one dolly-module Worker stays. Four pairs in one tab
leave four. page/process-supervisor.mjs:464 (#remember) replaces the first caller's cached module by
key once it has ended; its expiry then meets another object and ends neither. cc's own wrapper spawns,
which goes one by one; an agent's programs side by side can do this all day in the workspace
(20261222-045827).

The page's code only: no image changes. Done when concurrent execs of one module leave no Worker after
the grace, in both browsers, with a small deterministic test that fails on the old code. Codex trials it.

22 December: fixed on fix/module-worker-left (27b9d7117): test/module-worker-browser.mjs fails on the old page
([1, 2] Workers for [1]) and passes in Chrome and Firefox here. Closed when the round passes with it.

Codex: 10 of 10 in Chromium (median 8.9 s) and Firefox (13.5 s) on 27b9d7117's bytes.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
