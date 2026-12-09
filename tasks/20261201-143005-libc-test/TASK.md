# musl's libc-test inside Dolly: what today's libc passes, the new libc's acceptance list

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: libc,iteration,0.1.10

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

## State, 3 December 2026, 22:59 JST: round 3's libc, every failure by cause

On round 3's inputs (`capture`'s pre-flight of `round/seed-2` with `fix/round3-a`, Chromium):
606 of 690 pass, 62 fail, 8 time out, 4 cannot run, 10 do not build (`expected.txt`,
`33ffa3a5a`). Against round 1's 603: `syscall-sign-extend` with `-pthread` (the `syscall()`
macro) and `pleval` both ways pass; `wordexp` builds now that the libc has it. The recipe now
builds what upstream's Makefile has but no program's rule names (the objects the dlopen tests
load), links those four tests with `-rdynamic`, and keeps three things clang 24 refuses in the
tests' own code as warnings. Each failure's own words were read in a session.

Dolly's answers:
- No `fork` (ENOSYS): `fflush-exit`, `pthread_exit-dtor`, `fcntl` with `-pthread` (its child);
  `daemon-failure` does not build (`daemon` is left out: its child goes on as the program).
- Threads only with `-pthread`: 11 tests fail only without it, where starting a thread is ENOTSUP.
  `sem_init` cannot run there (126): it joins the threads `pthread_create` refused, whose handles
  it never set, and the join's read is out of bounds (`work/libc-evidence/libc-test/NEW-LIBC.md`).
- No AF_INET in the sandbox: `socket`.
- No load-time link against a shared object, only dlopen: `tls_align` does not build.
- No inode limit, reported as zero files (as btrfs): `statvfs`.

musl's own (upstream 1.2.6's code does the same):
- `wordexp`: WRDE_NOCMD refuses braces outside quotes, WRDE_UNDEF is ignored, and `$1`/`$2`
  are its own arguments to the shell.
- `strptime`: `%s` parses without effect, `%z` takes four digits.

Gaps in the libc or its contract:
- `pthread_cancel` and `pthread_kill` are ENOTSUP: `pthread_cancel`, `-points`,
  `pthread_cancel-sem_wait`, `pthread_cond_wait-cancel_ignored`, `raise-race`.
- Priority-inheritance mutexes are ENOSYS: `pthread_mutex_pi`, `pthread_robust`.
- SysV IPC: `shmget` is ENOSYS (`ipc_shm`), while `msgget` and `semget` are not in the libc at
  all, so `ipc_msg` and `ipc_sem` do not build. One of the two answers is wrong.
- `setrlimit` refuses every change, lowering a limit too (EPERM): `sscanf_long`, `malloc-oom`,
  `pthread_atfork-errno-clobber`, `pthread_create-oom`, `setenv-oom`, `rlimit-open-files`.
- `sigaltstack` is ENOSYS.
- `sem_open` fails with ENOENT (with `-pthread` the test times out).
- `munmap` of part of a mapping fails with EINVAL (`malloc-brk-fail`).
- dso@0: `dlsym` finds no `main` in the program, and a reopened object's symbols read 0
  (`dlopen`); `tls_align_dlopen`'s dlopen fails; `tls_init_dlopen` finds no object;
  `tls_get_new-dtv` opens its object by bare name, which is found from its own directory but
  not from the run's.
- `api/main`: `<aio.h>` is missing, and `<unistd.h>` lacks `_PC_TIMESTAMP_RESOLUTION` and
  `_SC_XOPEN_UUCP` (`stddef.c`'s type inside `offsetof` is the test's own).
- Not read further: regex back-references (`regexec-backref`, `regex-backref-oob`, as in
  Emscripten's libc), two hexadecimal `strtold` inputs past binary128's precision, and two
  `fmaf` cases half an ulp off.

Closes when round 3's demo suite passes `libc-test-browser.mjs` against this list.

## State, 4 December 2026, 01:55 JST: the runner runs from upstream's directory

The runner ran each program from a bare scratch directory, where `tls_align_dlopen` and
`tls_init_dlopen` found no object: they open `src/functional/...`. It now runs them as upstream
does, from a directory where `src` names the build tree (`c648a89be`, round 4): 608 of 690 pass
(`tls_align_dlopen` both ways), 62 fail, 8 time out, 2 cannot run, 10 do not build, measured in
`capture` on round 3's inputs. `tls_init_dlopen` runs now and reads its thread-local pointer as
null: dso@0 left the loading thread on the copy of a library's thread-locals its start function
set up, unrelocated. That, a reopened library and `dlopen(NULL)`'s scope are fixed on
`fix/dso-a` (the loader's JavaScript, no image), for after round 4.

Left in dso@0: `tls_get_new-dtv` opens its object by a bare name with an `$ORIGIN` run path. The
client opened such a name from the working directory, where musl searches `LD_LIBRARY_PATH`, the
program's run path and the system's directories. On `fix/dlopen-search` libc's `dlopen` searches
as musl's dynamic linker does (`ldso/dynlink.c`'s order, `/etc/ld-musl-dolly.path`, `$ORIGIN`),
never the working directory, and `cc` keeps a program's `-rpath` as its custom section
`dolly.runpath` (wasm-ld writes a run path into a shared object's `dylink.0` only), which the libc
reads through `/proc/self/exe`. Measured in `capture` on round 3's inputs with that libc
(`build:runtime`, `default`, `system`, `libc-test`): `tls_get_new-dtv` with threads loads its
object from the run's directory once its program carries the section (appended by hand, as `cc`
will write it), and so through `LD_LIBRARY_PATH`, the path file and `/usr/lib`; an absent object
fails, and one only in the working directory is not found. `dso-browser.mjs`'s new checks pass in
Chromium and Firefox, and libc-test is 610 of 690, unchanged. The driver's half reaches images a
round after the libc's (a round builds with the compiler the previous one pinned); `fix/round6-a`
then checks the run path and `tls_get_new-dtv`.

Read further, two more are musl's own. Regex back-references: upstream 1.2.6's `src/regex`
compiled natively fails `regexec-backref` and `regex-backref-oob` with the same matches as Dolly.
`strtold`'s two binary128 inputs: `hexfloat` keeps 29 hexadecimal digits and stands for any
further nonzero ones by half the last kept digit's unit, which is a tie when the leading digit is
1 (29 digits are then 113 bits), so both round to `0x1.1111111111111111111111111112p+0`, the
result Dolly prints.

Read further: `fmaf`'s cases are musl's own (upstream 1.2.6's `fmaf.c` compiled natively gives the
same results: its halfway check assumes a normal float, and these round to subnormals).
`sigaltstack` stays Dolly's answer: the libc runs a handler on the stack the program is on, and
the stack overflow an alternate stack is for is a trap in WebAssembly, never a signal. SysV IPC's
two answers follow `omit.txt`'s rule (what either earlier libc defined stays): Emscripten's had
`shmget`, neither had `msgget` or `semget`. `setrlimit` (limits a child inherits) and
`pthread_kill` with `pthread_cancel` (a signal to one thread) need the process contract, whose
shape is the owner's. Priority-inheritance mutexes: `fix/libc-gaps-a`.

Read again, three of the gaps above are not: `<unistd.h>`'s `_PC_TIMESTAMP_RESOLUTION` and
`_SC_XOPEN_UUCP` are musl's own (1.2.6 defines neither); `sem_open` needs `/dev/shm`, which
Dolly's read-only `/dev` lacks, and `link`, which its file system refuses (ENOTSUP), and named
semaphores are for memory shared between processes, which Dolly has not (Dolly's answer);
`munmap` of part of a mapping is EINVAL by design (`mmap.c`: a mapping is an allocator block,
and WebAssembly cannot revoke part of its memory).

`fix/dso-a`, its two loader commits: the loading thread's thread-locals, one library for its
bytes however often opened, `dlopen(NULL)` as the global scope, and a program function's own table
entry from `dlsym`, `main` among them. `dlopen` and `tls_init_dlopen` pass both ways, measured
alone in `capture`: 612 of 690. With it, Python's browser test (CPython's extension modules,
ctypes' `CDLL(None)`) passes in Chromium and Firefox on Python's closure built in `capture`.

`fix/libc-gaps-a`: priority-inheritance futexes in the libc (`futex.c`), so `pthread_mutex_pi`
and `pthread_robust` pass with threads: 610 of 690 with the runner above, measured in `capture`
on round 3's inputs (`build:runtime`, `default`, `system`, `libc-test`), no other result changed.
Its second commit brings `dolly-dso-0.wat`'s comment in line with `fix/dso-a`'s loader. The two
together, in round 5: 614 of 690 expected.

## Closed, 9 December 2026

`demos/libc-test` is in v0.1.10 (`3c4caed3e`): libc-test at its pin, built both ways inside Dolly
and diffed with `expected.txt` by one command. Round 10o (`b08125a3f`) passed
`libc-test-browser.mjs` on the new libc: Chromium 207 s, Firefox 214 s. The new libc's results
against this baseline are `20261201-093700-arch-06`'s.
