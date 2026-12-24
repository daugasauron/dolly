# One core round: what goes in, in what order, and what stays out

Auditor A1, 24 December 2026. From the open tasks on main (cb0343a03; 115 of today, 62 older; those that touch the core read, the rest by title),
and from `swarm/core-batch` and `round/0.1.12`. Nothing is implemented. Tasks are named by their last word group; the numbers are in the tables.

## What this round would unlock

1. A program can start a server or a helper that outlives it. Python, Janis, Lean and Go can say so truthfully; today two of them say yes and do nothing.
2. A program can give a child a terminal of its own by the usual calls (`openpty`, `login_tty`), so terminals and agent panes need no copied code.
3. Ctrl+C ends a program that waits for a connection.
4. A removed directory, a full disk or a lack of memory no longer ends the session, loses a file or keeps other programs from starting.
5. `cc -o /dev/null` and `rm /dev/null` no longer destroy the device for the rest of the session.
6. `find`, `xargs`, `grep -c`, `sort`, `sed` and Slop do what scripts written elsewhere expect; three of these lose files or work silently today.
7. A program can wait for a network answer instead of asking every 10 ms.
8. `ps` can say since when a program has run. If the owner agrees, programs also learn the machine's true processor count and use all of it.
9. About 14 ports can drop their own code for sessions and terminals, and 7 more theirs for small poll and socket answers.
10. Not in it: faster system calls, `fork`, job control, shared memory between processes. No small change gives these.

## Before anything: four things that rebuild nothing

| | why first |
| --- | --- |
| **Decide on `round/0.1.12`** (213 commits) | `swarm/core-batch` starts from it. A2 tried it: its 23 own commits go onto main alone, with a small conflict in a README and a task |
| **round-builds-catalog-twice** (021856), small, `scripts/round.sh` | This round changes the kernel and the compiler, so both seeds change. As the script stands, the whole catalog is then built twice, over 6 hours each time |
| **kernel-change-is-not-built** (021855) with **stale-kernel-checkout-guard** (20261222-073914), small, scripts and docs | Else a kernel mend is "tested" on the old kernel, and `core-impact.sh` answers "Rebuilds: none" |
| **kernel-runs-without-a-browser** (024614), a day, tests; and **aretha-without-a-core-test** (022219), a day, tests | They are the proof for half of the table below. The driver exists in `scratch-A1/k` |

Several tasks say "kernel only, no image is rebuilt" (seeing-pipes, phone-tilt). That is no longer so: since ae05d6f53 a kernel change rebuilds every image.

## 1a. Belongs in the core round

"Every image" unless said otherwise. Small: hours. A day: with its tests. Native: the kernel's own sources built by gcc with the address and
undefined-behaviour checkers, no browser (`scratch-A1/k`, `fuzz.c`). **Done**: written on a branch.

### First: faults that lose data or end the session

| Task | Size | Proof before the round |
| --- | --- | --- |
| rename-loses-old-file (20261222-001023) | **done**, core-batch | its Node test; native, below |
| full-disk-locks-out (20261223-011800) | **done**, core-batch | `fs-growth` case; `kernel-malloc.artifacts` |
| removed-directory (021840) | small; 20 lines are in `scratch-A1/fs-fixed.c` | native, below |
| cc-output-replaces-dev-null (021850), kernel half | small | native: rename over, unlink and rename of a device; then the real `rm` in one image |
| the same, `cc` half (`publish_file`) | small, takes lines away | targeted build of `llvm-cc`; **works in images only a round later**, which the kernel half makes harmless |
| `open` that empties a file, then says ENOMEM (024615, first line) | small, same function group as the rename | native with failing allocations |
| find-exec-braces (021854) | small | `scratch-A3/native/proof.sh`; a case in `shell.json`. core-batch only refuses `{}.bak`: no file is lost, but the script fails |
| xargs-children-eat-the-list (022947) | small, three lines | `scratch-A3/native/follow.sh` |

### Second: what unlocks programs

| Task | Size | Proof before the round |
| --- | --- | --- |
| spawn-its-own-session (20261223-161000) | **done**, core-batch (kernel, libc, Janis) | its cases passed once in Chrome and Firefox with a trial kernel; native, below. Left: IceWM and Emacs by hand |
| spawn-new-session-promised (021905): Python, Lean, Go, and the cuts in Emacs, Codex, Padu, Pi's window | a day, packages only, needs the row above | targeted builds of `python`, `lean`, `go`; one parent-ends case each |
| **A child on a terminal of its own** (workarounds-by-cause, row 2; no task of its own) | small, **libc alone** (see "Order", 2) | a libc fixture: `openpty`, `vfork`, `login_tty`, `exec`; `tty` and `/dev/tty` in the child |
| blocked-socket-calls-ignore-signals (021838) | small, libc | two cases in `process-interrupt.c`; the line of Python |
| http-never-waits (021844) | a day: kernel, `client.c`, `libcurl.c`, one line of page code | time to first byte and throughput measured before and after, both browsers. The driver cannot prove it without a stand-in for the page |
| fionread (now in 20261225-005614-a-pipe-from-outside), poll's POLLRDNORM (20261222-155100, part 1), SO_PEERCRED and SO_REUSEADDR on local sockets (row 10, no task) | small, one commit | native for the kernel part, a libc fixture. FIONREAD fits in the poll answer's unused 32 bits (`dolly_process_poll_result.reserved2`), so no layout changes |
| process-times (020038), the start alone | small | native |
| eight-programs-on-the-card (20261225-045933), added on 25 December | small: a count and an error of its own (a guess) | a ninth program with the card under cher; the memory eight more scopes take, measured |
| threads-that-wait-by-spinning (023528), `sched_yield` | small, but **measure first** | the queued run of `fall.c`; linked into one program, no round needed |
| processors (020031) | **done**, `swarm/fast-processors`; the owner decides | a row in `browser-apis.test.mjs`; the largest build with a high count |
| memory-size-means-two-things (021942) | a day, libc | one source with and without `-pthread`; DuckDB's first join |

### Third: goes along because the lines are open

| Task | Size | Proof |
| --- | --- | --- |
| pipe-poll-says-writable (021839) | one line | native: `./link pipe` shows it today |
| special-files-five-ways (021945) | a day, kernel | native; `stat` against `fstat` for each file |
| leftovers-of-the-old-filesystem (021941) and contract-numbers-kept-by-hand (023010) | small, about 80 lines less | native, socket and image tests |
| small-from-random-runs (024615), the rest; small-differences-from-posix (021944), its first two | small each | native |
| nested-lease-rotate (20261221-161915) | small, `host/input/kernel.c` | needs a test first: rotate under a nested lease |
| dso-thread-locals-leak (20261222-054019) | a day, libc and the loader | the plugin's 1,024 joins, both browsers |
| slop-quotes-in-default (022948), slop-differs-from-sh (021857) items 1, 2, 3 and 7 | small each | `scratch-A3/native`, 210 scripts beside dash and Bash |
| sort-options-after-key, grep-count-names-no-file, vi-plus-line (20261222-233803, 20261223-205837, 20261223-065800) | **done**, core-batch | `shell.json`. Its comparison of configure scripts' answers was stopped: finish it, since a changed `sed` or `grep` can change any port |
| aretha-header-small-gaps (022218) | small | aretha's core test, above |
| driver-is-a-hand-list (021853): `cc -c a.c b.c`, `-E -MD` | small | targeted build of `llvm-cc`; a round later in images |
| contract-and-code-disagree (021939), contracts-that-no-longer-hold (021843): the comments in WAT, headers and libc | small, no instruction changes | the builds. Their `docs/` part can go today |

## 1b. Page side only: no rebuild, never wait for the round

module-worker-left-behind and gpu-conversation-crashes-tab (both mends are on main; their tasks say "close when the round passes"), refused-thread-start-slot, session-restore-transfer,
one-try-for-what-the-browser-gives, two-tabs-one-save, thread-start (`swarm/fast-calls`, after its note), gpu-round-trip, gpu-submissions, gpu-one-at-a-time,
gpu-batches-wait-for-another-scope, phone-textures (Godot is rebuilt), http-option-misspelt, consent-asked-in-two-ways, small-page-faults,
program-outruns-the-page, embedding-answers-that-vanish, sound-after-a-touch (way 1), sound-gone-after-a-phone-call, first-tap-on-a-phone, first-start,
own-image-takes-40-seconds (way 1), the five on network, memory and phones (024053 to 024058), what-a-new-module-writes-by-hand (its first way).
wat-assembler-silent and build-rewrites-packs are scripts: no rebuild either.

## 1c. Packages only: the round rebuilds them anyway, so they ride free

Each must pass a targeted build first, or it can fail the round. In order of worth:

| Task | Rebuilds |
| --- | --- |
| **libraries-without-locks** (022837), with threaded-library-belief (022838) and sqlite-three-ways (021906) | openblas, sqlite, libxml2, sdl2 and their users. Results can be wrong today; the core gives all they need |
| amy-index-limit (021848), then remove-leaves-its-needs (021708) and packages-dont-say-their-weight (023450) | amy and what installs it. The first is urgent: 51 of 64 KiB are used, and old sessions keep the old limit |
| curl-json-at-file (021852) | curl and what installs it |
| python-decimal-slow (021956) with python-configured-for-the-old-libc (021943); python-brings-a-compiler (021703) | python and what stands on it |
| two-clipboards (021914), its first step; `clip` too is a package | the ports named there |
| glib-spawn-directory (021902), configure-answers-by-hand (021859, the wording), cmake-told-it-crosses (021858), emacs-without-optimisation (021900), library-built-twice (021903), rust-crate-patches-copied (021904), images-carry-what-they-do-not-use (023328), workarounds-whose-cause-is-gone (021907) | their own packages |

## 2. The order

**What others stand on**

1. `kernel/fs.c`, one after another: rename (done), then the removed directory, then `open`'s order, then devices refused. All four meet in `insert`, `renameat2`
   and `openat`. core-batch and my mend do not collide: tried today, see the end.
2. The session, then the terminal, then the ports. **The terminal is much smaller than the list of causes says.** The kernel already takes a program's
   terminal from its descriptors 0 to 2, and `openpty`, `login_tty` and `forkpty` are already names of the libc. What is missing beside the session flag is
   `ioctl(TIOCSCTTY)`, which answers ENOTTY and so makes `login_tty` fail in a `vfork` child. That is a few lines in `terminal.c`, no kernel and no
   contract. `forkpty` itself cannot work without `fork`; the ports call the other two. By reading, not run.
3. `sched_yield` before the processor count. With 16 told and an empty yield, Box3D became six times slower. If yield is not measured, leave both out.
4. special-files-five-ways before start times and pipes: else each adds a sixth way. If it is not ready, put the start time at the **end** of each process's line in
   `/proc/memory`. There the last word is `shared` or `unshared`, so a fifth word should break no reader; in `/proc/processes` it would follow free text.
5. http-never-waits alone in `host/http/kernel.c`.

**What collides in the same lines**

| Place | Who |
| --- | --- |
| `kernel/process-kernel.c`, `path_open_packet` | special-files, dev-tty-shares-the-open-file, watch-files, seeing-pipes |
| the same file, the list functions | special-files, seeing-pipes, processors (`/proc/memory`), process-times |
| the same file, `pipe_poll` | pipe-poll, fionread, seeing-pipes |
| libc `identity.c`, `posix_spawn.c`, `vfork.c` | core-batch, process-groups, memory-size |
| libc `gate.c` | blocked-socket-calls, signals-and-waiting-threads |
| libc `futex.c` | sched_yield, processors |
| `find.c`, `xargs.c` | core-batch, find-exec-braces, xargs, commands-disagree, and `swarm/tool-toybox`, which replaces `find` |
| `host/input/kernel.c` | nested-lease-rotate, lease-stack-four-times |

**Which are one task**

- spawn-its-own-session, spawn-new-session-promised and most of process-groups: with the session, `kill(-PID)` ends a command and what it started as long as the
  command itself lives. Left over: a leader that has ended, whose children can no longer be found.
- system-calls and file-threads: one cause, one kernel answering call by call.
- rename-loses-old-file and the first line of small-from-random-runs: the same fault, allocating after changing.
- contract-and-code-disagree and contracts-that-no-longer-hold; python-decimal-slow and python-configured-for-the-old-libc: do each pair together.
- window-frame-writes and "a large write isn't one write" in small-differences: one constant, `IO_CHUNK`, 16 KiB.

## 3. What should not be done now

**Too little gained, or not known**

| Task | Why not |
| --- | --- |
| system-calls, file-threads | The one try made calls slower in Chrome. The rest are guesses, or a pipe in shared memory: a design of weeks. Way round: larger pieces |
| http-admission-blocks-kernel | Seen when a test kept the page busy; nobody measured a user's page. It moves a verdict of the page's policy, so not on a guess |
| window-frame-writes | 0.5 ms of a frame's 5 to 6.5. A larger packet also costs stack in every thread. Measure on the phone emulation first |
| one-file-transfer-written-twice, macros for modules | Two users, both settled. Do it when a third module brings files in |
| lease-stack-four-times | Right, but input has no test for nested leases, and with X11 gone most programs hold none. Take the rotation now, the rest after X11 |
| signals-and-waiting-threads | A real fault, but it changes libc, the process contract and the supervisor, and no port was counted. First a fixture that shows it with Tokio, then the next round. Say it in `process-model.md` now |
| dev-tty-shares-the-open-file | Every flag of every descriptor moves. A batch of its own weight, as its task says; next round, on the native driver |
| cc-drops-no-undefined | Some ports will truly fail: the round would search instead of confirm. After a try with Meson's libraries |
| commands-disagree | First decide whether toybox takes over; else the same commands are mended twice |
| recipe-rows-repeat | It rewrites about 3,000 rows and collides with every waiting branch. When the branches are in |
| `cc` keeping `-g` data (in driver-is-a-hand-list) | Could make packages larger without anybody asking. Measure first |

**A change of contract that needs the owner**

| Question | My advice |
| --- | --- |
| Do programs learn the browser's processor count? (`nproc.c` says today: "never exposed") | yes, on a PC; four where memory is scarce, as the branch does. Not without `sched_yield` |
| `motion@0`: he said yes on 24 December to the module; its shape is his to see | in this round if its browser test is done by then, since it is kernel code |
| Which programs open which files: `/proc` lines or inotify (watch-files) | later; lines serve one demo, inotify three ports |
| `/proc/pipes` shows any program the last 48 bytes of any pipe (`swarm/pipes-seen`) | the counts yes, the bytes no: a key piped to a program would show |
| Process groups and job control | no: 19 group kills in 99,642 agents' calls, and the session covers most |
| `/tmp` is saved with a session, the document says it is not | he decides which; then one line |
| Passing descriptors between processes (Ladybird, Wine) | not before somebody has measured Ladybird's frames as copies |
| Small additions: the session flag, bytes waiting in `poll`, the peer's number on a socket, a waiting time in the HTTP poll | all are additions; no program built today breaks |

## 4. What the two branches settle

**`swarm/core-batch`** (23 commits): rename-loses-old-file, full-disk-locks-out, sort-options-after-key, grep-count-names-no-file, vi-plus-line and
spawn-its-own-session. Part of spawn-new-session-promised (libc and Janis; Python, Lean and Go not) and of find-exec-braces (refused, not replaced).
Not in it: the removed directory, `xargs`' input, `/dev/null`. Full disk is not wholly mended: free memory in holes smaller than 1 MiB still counts as room.

**`round/0.1.12`**: changes nothing in `kernel/`, `libc/`, `abi/`, `include/` or `programs/`. It settles no core task. For the page it has a program's patience for its memory
(762494fb9: most of two-flaky-tests and the first case of one-try) and the quiet about a missing graphics card.

**Others**: `swarm/fast-processors` is inside `swarm/pipes-seen`. `swarm/company-full-disk` is inside core-batch: do not merge it. `swarm/tool-ps` prints `-` where process-times would answer.

**Tried today, native, on core-batch's kernel with the removed-directory mend on top** (`fs-cb-fixed.c`, `k/build-cb.sh`; the patch applies without a conflict):

| Run | Result |
| --- | --- |
| Files against Linux, 2,837 sequences of 300 calls | no difference |
| the same, 5,233 of 60 | one: cutting an empty file to nothing by name renews its time, Linux keeps it. Without the branch too |
| Many processes, 7,499 storms; 7,569 with one allocation in 40 failing | no memory fault, nothing left open; one late wake, the known kind |
| the same with children that lead sessions, 9,740 and 9,825 | nothing |

Not covered by this: `kernel/malloc.c`'s new count (the driver uses the machine's allocator), the libc, and what a session means for Ctrl+C: the runs look for faults, not for who gets a signal.

## If the round must be small

core-batch as it is, the removed directory, devices refused, `xargs`, `find`'s braces, sockets and Ctrl+C, `pipe_poll`, TIOCSCTTY, and Python, Lean and Go
taking the session. Beside it libraries-without-locks. All but the last are written or small; most can be proven before the round starts.
