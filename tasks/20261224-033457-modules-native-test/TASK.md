# The modules' kernel sides can be tested natively, against a stand-in page

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,test,host,kernel,parked

## State
24 December 2026. The drivers exist and run; they are in `work/swarm/audit/scratch-A1/k/`, which is not in git. Nothing is in the repository. It continues 20261224-024614-kernel-runs-without-a-browser, whose shim it uses: do that one first.

## What is there
| file | what it does | lines |
|---|---|---|
| `page.h` | the page's half of 13 modules, answering late, twice, never, too long, with a wrong number, or switched off | 70 |
| `modules.c` | six programs at a time use gpu, audio, microphone, nena, http, packages, upload, download, html, clipboard and touch while sessions are saved; they are killed, end or exec in mid-call | 68 |
| `screen.c` | nine programs in a tree share display, input and aretha; a model of what a window manager was told is compared with `/dev/win`, and the shown frame with the window | 67 |
| `nth.c`, `limits.c` | each allocation of 42 calls refused in turn; full tables, pipes, paths and folders | 100 |
| `silent.c` | a page that never answers | 10 |
| `build-any.sh`, `files.c`, `shim.h`, `guest.h` | the build and the shared shim | 190 |

The lines are up to 1000 characters long. Tidied it is perhaps 1500 lines (a guess), which is its real price. `ring.c` and every `host/*/kernel.c` compile unchanged.

**Time.** The build of one driver took 16 s with gcc on a loaded machine. With AddressSanitizer and UBSan 5 to 7 runs a second of `screen.c` (3000 steps each) on one core. Ten seconds a driver with fixed seeds is enough for a test, a minute each by hand before a round.

**Reach**, lines run in under a minute: aretha 95%, `ring.c` 97%, packages 93%, download 90%, display 87%, http 87%, upload 82%, input 70%, clipboard 67%, touch 65%, snapshot 50%; gpu, audio, microphone, nena and html whole. Not reached: poll on their files,
the restore of a session, dso and runtime, and anything the real page does.

## What it would have caught
- 20261224-031200-second-gpu-open-waits-for-ever: 25 of 25 runs with `DOUBLE=1`; none in 140 once `reopen_busy` is 1.
- http's slots lost when the module is switched off (20261224-031201), and the temporary files left by an `open` that failed for memory.
- The two aretha leftovers in A1-small-when-something-runs-out. aretha has no test in the core at all (20261224-022219-aretha-without-a-core-test); `screen.c` would be its first.

It found no fault in display or input: 303 clean runs of `screen.c`, and 181 with one allocation in 60 refused.

## Where it would live
`test/native/` with `page.c`, one driver a module group, and `test/modules-native.test.mjs` that builds and runs them with fixed seeds. It must skip loudly without gcc. It rebuilds no image and runs in no round.
The stand-in page is a second description of each module's page side, kept by hand: when a module's contract changes, `page.h` changes with it. That is its running cost, and the reason to start small.

## Steps
1. The shim and the kernel test of 20261224-024614.
2. `screen.c` with `nth.c`: they need almost no page.
3. `page.h` for gpu, audio, microphone and nena, one code for all four; then http.
4. The rest only if a fault turns up there.

## Done when
`node --test test/modules-native.test.mjs` takes about a minute, fails on today's `host/gpu/kernel.c` because of the second OPEN, and passes with its mend.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
