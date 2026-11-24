# Seed fixes for 0.1.9: fstatat's AT_NO_AUTOMOUNT, cc's -Wl options in place

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: bug,libc,compiler,seed,0.1.9

Branch `fix/seed-0.1.9` (tree `work/seed-019`), from main `aab65ad87`. The two defects are those
of `20261121-055631-statx-automount` and `20261121-055631-cc-whole-archive` on
`feature/gtk-apps`, which hold the reproductions; this task holds what was done about them.

## State (2026-11-21)

Done on `fix/seed-0.1.9`, proved in Chromium and Firefox on the final seed (image inputs
`5368a811…`, compiler pin `536cc7a8…`); a third defect, tar's end of archive, came from the
integrator and is folded in. Left for the round: every image rebuilds, and its compiler stage
shows whether the pinned compiler is the fixed point (expected: see "What the seed change
costs"). Left for the GTK agent: removing the `gtk3` package's `statx` wrapper. The task stays
open until the round has passed on it.

## Proof

The tests: `test/fixtures/fs-check.c` (run by `test/cases/toolchain.json` in
`test/core-browser.mjs`) asks `fstatat(AT_FDCWD, "first.txt", AT_NO_AUTOMOUNT)`,
`statx(descriptor, "", AT_EMPTY_PATH | AT_NO_AUTOMOUNT)` and an empty path without the flag
(`ENOENT`); a step of `toolchain.json` builds an archive whose one member nothing names, with a
constructor that calls back into the program, and links it plain (the constructor does not run),
with `-Wl,--whole-archive libmember.a -Wl,--no-whole-archive` and with
`-Wl,--whole-archive,-lmember,--no-whole-archive` (it runs).

- Before (seed of main `aab65ad87`, image inputs `c22a18a7…`), `test/core-browser.mjs` in
  Chromium and in Firefox: `fs-check write` exits 40 (`AT_NO_AUTOMOUNT`: `EINVAL`), and the
  whole-archive step exits 1.
- The driver alone: `llvm-cc` rebuilt on that seed with the changed driver (only that image
  rebuilds; `compiler.cpp` is no image input, the pinned compiler is). In that image, opened as
  it is, the whole-archive step exits 0 in Chromium and Firefox. (`DOLLY_IMAGE=llvm-cc
  node test/core-browser.mjs` does not test that image's compiler: the workbench composes on
  `system`, whose `cc` is the seed's.)
- After: that compiler pinned (`DOLLY_SEED_COMPILER_SHA256=c7b61dda…`, `ae79a1bd3`) with the libc
  fix, image inputs `cfbc5506…`, `system` and its closure rebuilt on it (30 images, 41 minutes at
  one job on a machine at load 30). `test/core-browser.mjs` passes in Chromium (105 s). In
  Firefox it ran into its 120-second deadline twice on that machine, so the toolchain steps, the
  part that holds both tests, were run alone with a longer deadline (`runSteps` on the workbench,
  as the test does): they pass in Firefox (95 s) and Chromium (65 s). The whole core suite on a
  quiet machine is the round's.

Commits: `db62c9010` (libc, closes the libc part of `20261121-055631-statx-automount`),
`63733f245` (driver, closes `20261121-055631-cc-whole-archive`), `ae79a1bd3` (the pin).

## tar: the end of an archive (from the integrator, `20261121-090524-tar-end-blocks` on main)

- `programs/commands/tar.c` (`0fa489e51`): the file ending where a header would start, after
  at least one member, is the end of the archive, as GNU tar reads it. An empty file is still
  no archive, and a file cut inside a header or a member is still refused. Test: an assertion of
  `test/core-browser.mjs` cuts the fixture archive after its last member (read, the file is
  there) and inside a header and a member (refused). Before, in Chromium and Firefox:
  `tar: /tmp/core-ended.tar: read header ./dated/file: I/O error`.
- sbase's tar, the `tar` package (`72cfdc2ad`): `demos/tools/sbase-tar-end-blocks.patch` (two
  lines) writes the two blocks after the last member, staged and applied beside the package's
  spawn patch, with its row in `config/upstreams.json`. Test: the package's case in
  `demos/tools/test/amy-cases.json` checks that the last 1,024 bytes of an archive it writes are
  zeros. Before: that check exits 1 on an archive written by 0.1.8's `tar` (the binary of the
  released image, run in a session), in both browsers; and the fixed `tar.c` reads that archive,
  the reported case. After: the tar session of the case file passes in both browsers.

## The final state, measured

On the seed of `72cfdc2ad` (image inputs `5368a811…`), with `system`, `default`, `curl`,
`transfer`, the two client libraries and `tar` rebuilt on it (38 images): `test/core-browser.mjs`
passes whole in Chromium (39 s) and Firefox (64 s), the three seed fixes' tests in it;
the tar package's session passes in both; the source suite passes (401). Not run: the rest of
the browser suite and the demos, which need the catalog on this seed.

## What the seed change costs

Every image rebuilds: image inputs `c22a18a7…` (main `aab65ad87`) to `5368a811…`.

The compiler was pinned twice. `ae79a1bd3` pins `llvm-cc` built on the old seed with the new
driver (`c7b61dda…`): it holds the old libc. `3d52796e0` pins `llvm-cc` built again by that
compiler on the seed with the fixed libc (`536cc7a8…`; python, llvm-tablegen and llvm-build
rebuilt for it, 2 h 40 min at one job on a loaded machine): new driver, new libc. A round builds
`llvm-cc` from the same sources and libc (tar is no part of it) with a compiler that generates
the same code, so the same bytes are expected and one round should do. That was not measured:
it takes the LLVM chain once more.

## Second batch, for the next round (from the integrator, 2026-11-21 22:57)

1. `sigaction` (`process/signal.c`) takes `SA_NOCLDSTOP`: no child stops in Dolly (`SIGSTOP` is
   refused), so the flag is met by doing nothing. `SA_NOCLDWAIT` stays refused: it changes what
   `wait` returns. Closes the libc part of `20261121-221312-sigaction-nocldstop` on
   `feature/gtk-apps` (removing the `gtk3` wrapper and Geany's build are the GTK agent's).
   Test: `test/fixtures/process-sigchld.c` installs its SIGCHLD handler as GLib does
   (`SA_RESTART | SA_NOCLDSTOP`) and is called when its child ends.
2. `getpwuid(0)`. Finding: no session has an entry for user 0, and none can: the process
   library's `getpw*` (`process/libc-stubs.c`) answered "not found" for every lookup by design
   ("no user or group database"), and nothing reads `/etc/passwd`, which no image holds. So
   `getpwuid(getuid())` failed, which POSIX programs do not expect of their own user: GLib warns
   and calls the user "somebody".
   Decision: the entry belongs in the process library, not in an image's `/etc/passwd`. There is
   one user in every image, the kernel already gives each session its home (`HOME=/home/dolly`,
   `kernel/dolly.c`), and a file would need a parser in libc and a copy in each of 268 images
   that could then disagree with the kernel. `getpwuid(0)`, `getpwuid_r`, `getpwnam("dolly")`
   and `getpwnam_r` answer one entry: name `dolly` (the name the kernel's home already carries),
   uid and gid 0, directory `$HOME` (`/home/dolly` without one), shell `/bin/slop`; any other id
   or name is not found, without an error, as POSIX has it; `getpwent` yields the entry once.
   Groups stay as they were (no entry): nothing met needs one, and a group name would be a
   second invention. Still no `id` or `whoami` command: that is the owner's (docs/slop.md).
   Test: `test/fixtures/process-lifecycle.c` (the entry by id, by name, reentrant, `ERANGE`,
   another id, the walk).

Before (seed of `72cfdc2ad`, image inputs `5368a811…`), `test/process-browser.mjs` in Chromium
and Firefox: `sigchld` and `lifecycle` exit 1, and nothing else fails.

After (`4d0b7af65`, `6a3fdc244`; image inputs `09db1d12…`, `system` and its closure rebuilt):
`test/process-browser.mjs` passes whole in Chromium and Firefox.

The compiler for this seed (`caa512960`, pin `a737d133…`): `llvm-cc` built again on the seed with
both changes, since both are in the libc the compiler links (the LLVM chain once more, 2 h 50 min
beside the round). Final image inputs `55126e0d…`; on it, with `system` rebuilt,
`test/process-browser.mjs` (Chromium 63 s, Firefox 64 s) and `test/core-browser.mjs` (43 s, 49 s)
pass, and the source suite (401). As before, that a round's `llvm-cc` gives the pinned bytes is
expected and not measured.

## Other seed tasks

`tatr ls :seed` has three more open: `modules-r4` (a design change), `cc-flto` (done, waits for
its own closing) and `c-thread-local` (needs a change to LLVM). None is small and certain:
nothing folded in.

## Closed (2026-11-25)

Round 019d passed on `integrate/0.1.9` `9f9653aec` (`scripts/round.sh verdict` in `work/integrate-018`: seed, images, the compiler's fixed point, lint, the suites in Chromium and Firefox with every demo, and the GPU stage), merged into main at `f905fd570`, tag `checkpoint-2026-11-25`. Both batches are in main, and the round's compiler stage showed the pinned `llvm-cc` is the fixed point.
