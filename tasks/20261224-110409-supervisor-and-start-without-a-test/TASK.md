# No node test watches the process supervisor, nor the check of an image's bytes as it starts

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,test,boundary,security

## State
Found by running, 24 December 2026, at main 53bd3e93a, as `tasks/20261224-032225-guards-nobody-watches` was: each `if` that refuses switched off in turn in a copy, the node tests run. Nothing is changed. The four files that task named as not tried. **Every check is there today and works; none is a hole.** One bound does not reach as far as its comment says: the task kernel-may-start-any-number-of-workers.

## The finding

| File | Survived, of | With the new tests | What had nothing behind it |
| --- | --- | --- | --- |
| page/process-supervisor.mjs | all of 74, no node test | 53 | a call's fields before the kernel gets them (`:869-877`); an answer longer than its room; a thread or process number the kernel gives twice (a Worker nobody would end); a Worker speaking for another process; 56 processes and 4 GiB |
| page/packaged-snapshot.mjs | 22 of 27 | 10 | **the hash of a pack as an image starts** (`:291`): the test there is asks the other reader, `packagedSystemSnapshot`; an image's metadata against the catalog (`:73-115`); a broken download taken up again, three times at most |
| page/process-abi.mjs | 11 of 17 | 6 | the stamp of another process ABI (`:36`), two libc stamps (`:19`) |
| page/wasm-interface.mjs | 32 of 47 | not written | none found: what it reads, the browser compiles or links next, and refuses. By reading |

What survives still: in the supervisor mostly the kernel refusing its own process, a process that ended meanwhile, and the module cache; elsewhere checks another one repeats. Read, not proved one by one.

## Ways to reconcile
Recommended: take the three finished tests from `work/swarm/audit/scratch-A5/tests/` into `test/`, with the six of `test/boundary-guards`. 17 cases, about 2 seconds together, no browser.
- `process-supervisor.test.mjs`: the real supervisor between a kernel and Workers made up by the test, so either may say anything
- `image-start.test.mjs`: a small image directory made on the spot, its files changed one at a time
- `program-stamps.test.mjs`
They pass on main and on round/0.1.12, five times over each. Like `process-abi.test.mjs` they need a built tree: `build/process-minimal.wasm`, `dist/dolly-process-0.wasm`, the four small `dist/dolly-*` modules `page/generated.mjs` imports. They rebuild nothing.

Not tried: exec (`#exec`), the deferral of a call and its 5 seconds, held modules over 16 MiB.

## Done when
The three are in `test/`, and with `packaged-snapshot.mjs:291` or `process-supervisor.mjs:920` switched off one of them fails.

Closed, 27 December 2026. In the release: `test/process-supervisor.test.mjs` and `test/image-start.test.mjs` (c6b14ab4a).
