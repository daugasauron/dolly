# musl's libc-test inside Dolly: what today's libc passes, the new libc's acceptance list

- STATUS: OPEN
- PRIORITY: 260
- TAGS: libc,iteration

Step 2 of `20261201-093700-growth-01` and the baseline of `20261201-093700-arch-06` (Dolly's own
libc, the owner's focus from the evening of 1 December). Ports find the libc's gaps one at a time, each a
seed round (six of 0.1.9's twelve seed changes were adapter fixes). musl's own test suite,
libc-test (functional, regression, math), built and run inside a Dolly session with the image's
`cc`, finds them first and gives a table of what the libc does: the acceptance list a libc of
Dolly's own must meet.

## Done when

- libc-test pinned (a commit and its archive's SHA-256), built and run inside Dolly against
  today's libc (the served v0.1.9 has it: no `process/` change since), its per-test results in
  `work/libc-evidence/libc-test/` and summarized here: passed, failed, refused at build, with the
  failures grouped by cause.
- The run is repeatable by one command, so the new libc can be measured the same way.

## State, 1 December 2026

Baseline measured on today's libc (served v0.1.9, `system` image, Chromium headless): libc-test
`63e36e934e8f` built by upstream's Makefile inside Dolly, each test under `timeout 20`.

| part | programs | pass | fail | timeout | cannot run | not built |
| --- | --- | --- | --- | --- | --- | --- |
| functional, regression, musl; upstream flags | 146 | 91 | 31 | 1 | 3 | 20 |
| the same with `-pthread` | 146 | 102 | 26 | 5 | 4 | 9 |
| math | 199 | 190 | 9 | 0 | 0 | 0 |

The failures by cause, with each test named, are in `work/libc-evidence/libc-test/SUMMARY.md`.
In short:
- **By design or not in `system`:** no `fork`, `syscall()`, AF_INET or `dso@0`.
- **Missing interfaces:** SysV IPC, `wordexp`, `<aio.h>`, two `unistd.h` names; `_POSIX_SPAWN`
  and three other options advertised as unsupported.
- **Behaviour:**
  - `setrlimit` refuses even lowering a limit;
  - `pthread_cancel` and `pthread_kill`, PI and process-shared mutexes are ENOTSUP;
  - a program without `-pthread` gets a libc with no threads at all;
  - `sem_open` fails;
  - `strtol`'s end pointer is wrong: Emscripten's own replacement of musl's `strtol` (musl's
    is correct);
  - `strptime`'s `%s` and `%z` fail;
  - regex back-references fail;
  - `flockfile` traps on an unaligned atomic;
  - `statvfs` reports 0 file nodes.
- **Vacuous:** `functional/fcntl` passes as written only because `fork` fails (its child never
  runs); no other test passes that way.
- **Math:** directed rounding modes are defined but cannot be set (WebAssembly rounds to
  nearest only).
- **Tools:** `cc` refuses `-frounding-math`, there is no `ranlib`, and no `-lcrypt` or
  `-lresolv`.

In the repository (branch `feature/libc-test`, `3c4caed3e`, not yet on main): `demos/libc-test`,
an image that builds libc-test at its pinned commit both ways (it declares `dso@0`, so the
dynamic-loading tests run), `libc-test` to run them, and `expected.txt`, today's 690 results
(281 and 292 pass), identical in Chromium and Firefox. `demos/libc-test/test/libc-test-browser.mjs`
diffs a session's output with the list (passes in both browsers, about 205 s each). A libc change
updates the list with it. Left: merge to main with arch-06's first step.

## State, 3 December 2026: Dolly's own libc (arch-06 round 1)

The same 690 tests on round 1's images (Dolly's own libc), the list read off a session in
Chromium and in Firefox (identical): 603 pass (297 plain, 306 with threads) against 573, 73 fail
against 88, 14 do not build against 29. Thirty pass that failed or did not build before, among
them `flockfile-list`, `pthread-robust-detach`, `search_hsearch`, `ipc_shm`'s build and the
mutex tests' builds; none that passed fails. `expected.txt` is this list (round 2).
