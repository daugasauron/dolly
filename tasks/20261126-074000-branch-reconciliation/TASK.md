# Branch reconciliation: what each local branch ahead of main holds that main lacks

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: release,branches,0.1.9

The owner (2026-11-26): "There is no rush in getting the release out, I do not want to lose work
on branches etc." A report, not merges: for each local branch ahead of `main` (`1a3752ed5`), what
`git cherry main BRANCH` says main lacks, read commit by commit, and what to do with it.

Left out, as active: `integrate/0.1.9b`, `integrate/0.1.9c`, `port/ladybird`,
`feature/ladybird-desktop`, `fix/core-0.1.9`, `fix/core-0.1.9-mmap`, `fix/category-apps`,
`feature/qt`, `merge/ladybird-qt`, and the paused Chromium branches (`port/chromium`,
`port/chromium-blink`, `port/chromium-gfx`, their status on main).

The four answers: **(a)** in main in substance (the commit named), **(b)** superseded (by what),
**(c)** to merge, with its risk and what it touches, **(d)** to drop, with the reason. Every ref can
stay as it is: nothing here needs a branch deleted.

## (c) To merge

1. **`proposal/image-size-dwarf`** (`27eeb83f6`, 2026-11-03): the C runtime's archives stripped
   of DWARF (`emstrip --strip-debug` in `scripts/prepare-process-sysroot.sh`, one line in
   `scripts/build.sh`, `test/process-sysroot.test.mjs`): every compiler image 13.4 MB smaller,
   by its measure. Not on main (`prepare-process-sysroot.sh` strips nothing). Risk: a seed change
   (the process sysroot every program links), so a seed round and a full catalog pass; programs
   lose the C runtime's debug info in a debugger. The branch's other files are recipe pins of
   2026-11-03, to be redone, not merged.
2. **The 1,800-scripts record** (`8a0e841af` on `core/concurrent-pipelines`, the same text as
   `7ac67cd79` on `core/file-modes-2`): 30 lines in `tasks/20261006-121403-configure-survey`, the
   parse of every `#!/bin/sh` file in the cached upstream sources (Git, 0 A.D., CPython, CMake,
   curl, LLVM's utilities, ...) and what it leaves open. Main's task (closed) does not have it.
   Risk: none, a task's text.
3. **`core/stream-capture`'s second proposal** (`3dbf32ba4`, 2026-11-02): `dolly_append_file`,
   so that an image build's inputs reach the build's filesystem in pieces instead of whole
   (`dolly_write_file` truncates). Its first proposal is on main (`ab95a35dc`); this one was left
   as the owner's call and never decided (`tasks/20261101-221415-stream-capture`). Risk: the
   image contract `abi/dolly-image-0.wat` changes, so a catalog round; its kernel and Worker parts
   must be redone on today's layout. The owner decides first.

## (a) In main in substance

| Branch | Main lacks by patch | Where main has it |
|---|---|---|
| `core/firefox-process-memory` | 1 | the same subject on main ("Supervisor: the executable is copied from the file's blocks") |
| `core/kernel-boundary` | 1 ("UNVERIFIED on this base") | `3a509e05d` Replace Emscripten's FS with kernel file exports |
| `core/kernel-boundary-rename` | 2 | `6ebefdeaa` Trusted code calls the kernel by its exports' names; the other is a repin |
| `core/polish`, `core/polish-seed-1` | 10, 5 | `503e90fc6` (Janis reads all the terminal has); test -x of a directory, ls -i -t -L and the builder's snapshot removal by subject; the rest are pins and task notes of 2026-10-13 |
| `demo/lean`, `integrate/lean`, `core/install-memory`, `core/thread-memory-max` | 11 or 12 | `26985d4b1` and its successors: Lean's four images, stack@0 (`efa914781`); `lean-symbols.c` (`2416501fc`) went when main's Lean stopped needing it (`2493b117e`); the rest are pins of 2026-10-29 |
| `fix/donna`, `fix/donna-data` | 7, 6 (WIP) | `c5d773833` (ABI data), `0df7aa0b1` (amy server), `a9012f37b` (cases as files): tasks donna-abi-data, -amy-server, -expected-outputs closed 2026-11-11 |
| `fix/paste-touch` | 4 | three by subject on main; the fourth repins the docs package |
| `fix/selection-after-exit` | 2 | `b2ffe7c9a`'s subject on main; the other repins |
| `fix/src-layout` | 4 | `15037f809` (the layout) and the route commit by subject; the rest are its pins and task |
| `proof/seeds` | 5 (WIP and proof pins) | `a547a8e9a` Seeds: Rust's and Go's are the previous round's builds (task seed-019's proof) |
| `proposal/dollyfile-no-append` | 1 | `73486c95c` |
| `proposal/dollyfile-one-parser` | 1 | `da086a4c6` |
| `proposal/dollyfile-requires` | 1 | `11d0cfe45` (TOOL, LIB, HEADER, and HOST kept) |
| `proposal/host-mailbox-constants` | 1 | `ad5cc9538` |
| `proposal/http-body-limit` | 1 | `45e671913` |
| `proposal/http-limits` | 2 | `45e671913` and `cd29b091d` (the timeout bounds a wait) |
| `proposal/leased-device` | 1 | `246f0325d` |
| `proposal/slop-utilities` | 1 | `ad78dbef8` |
| `proposal/snapshot-no-session-name` | 1 | `c0745b240` |
| `core/stream-capture` (first commit) | 1 of 2 | `ab95a35dc` Image capture: the kernel streams it |
| `takeover-20260930` | 1 | its subject on main |

Every patch already on main (`git cherry` shows none missing): `check/cargo-on-next`,
`core/kernel-boundary-step4`, `core/npm-custom-images`, `core/release-fixes`,
`demo/overlay-word-wrap`, `fix/ending-flake`, `fix/round-018k-runner`,
`fix/terminal-pixels-flake`, `probe/gtk`, `work/slopyard-world`, `work/licences-2`,
`work/licences-3`.

## (b) Superseded

| Branch | By |
|---|---|
| `feature/gdk4-dolly`, `feature/timezone-runtime`, `fix/libcurl-effective-url`, `serve/desktop-21500c1e2`, `serve/ladybird-b8be75569`, `trial/0.1.9c` | contained in the active `integrate/0.1.9b`/`0.1.9c` (and `port/ladybird`, `feature/ladybird-desktop`): they reach main with them |
| `archive/native-zig`, `spike/self-host-zig` | `demos/zig`: Zig built inside Dolly, zig1 compiling the compiler to C (task self-host-zig closed) |
| `archive/patti-codex-*`, `archive/patti-ripgrep-*`, `archive/rustc-in-dolly-*`, `archive/tokio-dolly-*`, `archive/wasm64-native-agent-*` | `demos/rust` (rustc, std and Cargo built inside Dolly) and `demos/codex` (Codex built inside Dolly by Cargo): September's first routes (Patti, a native wasm64 agent) |
| `archive/http-concurrency-wip-20260930` | `c619e3aa1` and `b8b3a9f1b` (2026-09-12, multiplexed HTTP and its follow-ups, both on main), then http@0 |
| `archive/rts-arena-root-wip-20260930`, `archive/rts-handoff-wip-20260930` | `demos/rts` on main, with its replay, export, launcher and input tests |
| `core/dso-module`, `work/explicit-runtime` | task notes of 2026-10-06/07; both tasks closed on main with later records |
| `core/llvm-seed-trial` | "Trial, not for merging" (its words); the seed takes the compiler the previous seed built inside Dolly (docs/sources.md) |
| `experiment/dollyfile` | Lean's demo on main and the Dollyfile's COPY; its hello images measured a layout main did not take |
| `fix/console-flood` | `tasks/20261112-113519-console-flood` on main (closed): children's output does reach a pipe console, which its open console-children record doubted |
| `fix/streams`, `test/events` | `tasks/20261112-074502-supervisor-events` (closed 2026-11-13): the events as main has them; these are its WIP |
| `scratch/session-test`, `scratch/session-test-godot` | `fix/session-whole` (task session-whole-filesystem closed 2026-11-11) |
| `work/licences` | `work/licences-3`, wholly on main (0 A.D.'s licence texts in its recipes) |

## (d) To drop

| Branch | Reason |
|---|---|
| `core/file-modes`, `core/file-modes-2` | Permission bits, umask and chmod: Dolly has one user and no permission bits (owner, 2026-09-30, `tasks/20260930-100000-audit-04`; again 2026-10-14). Their ls and cp changes reached main by `core/polish`; their 1,800-scripts record is (c) 2 |
| `integrate/seed-1006`, `rebuild-batch` | recipe repins and task syncs of 2026-10-01/06 that later rounds replaced |

## How it was read

`git cherry main BRANCH` for each of the 80 branches ahead of main (70 with patches main lacks),
then each missing commit's subject, date and files; a commit of the same subject on main was
checked by its content where it mattered, and the rest by grepping main for the change itself
(a contract's export, a constant, a doc line). Data: `git cherry`, `git log -S`, the tasks on main.

## Decisions (integrator, 2026-11-26 09:00)

- (c) 1, `proposal/image-size-dwarf`: into the seed round of 26 November, which rebuilds the seed
  and the whole catalog anyway.
- (c) 2: on main (the configure-survey task's record).
- (c) 3, `core/stream-capture`'s `dolly_append_file`: after 0.1.9. It changes the image contract and
  must be redone on today's layout; the branch stays.
- `snapshot/deep-hedger-2026-11-24`: into the seed round (it adds files under demos/deep-hedger).
- (d): the branches stay; nothing is deleted.

## The paused Chromium branches (26 November, 13:00)

What `port/chromium` holds outside its stages is in `trial/0.1.9d` in substance: Janis's
WebAssembly on WAMR (`c3fc9c734`, as `cc6652ec4`), `require("..")`, `util.parseArgs` and
`assert` (`git cherry` equal), `import.meta.filename`/`dirname` (`da0a8d516`, the oracle's
cases), Go's goroutine blocked on a pipe or a terminal (`77d81effc`, in the Go patch), the Rollup
test. Left on the branch, paused with it: `tsgo` (`a93a213c5`, staged, needs the 9 GB slot) and
the Chromium stages (`chromium-*`, `bindgen`), whose state is in task `chromium`;
`port/chromium-blink` and `port/chromium-gfx` are its earlier tips. Main already has `gn` and
`d8`, the Chromium demo's packages that work.

So once 019f is merged and the seed round takes `port/ladybird`, `feature/ladybird-desktop`,
`fix/core-0.1.9-mmap`, `fix/category-apps` and `snapshot/deep-hedger-2026-11-24`, every branch
since 0.1.7 is on main but the paused Chromium work, `proof/seeds` (evidence) and the serve trees'
branches (`serve/*`, snapshots of `port/ladybird`).

## State, 27 November 14:35

Main is round 019g4's merge (`cfbe6bb70`). Branches since 0.1.7 with commits main lacks: the paused
Chromium work (`port/chromium`, `-blink`, `-gfx`), `proof/seeds` (evidence), `fix/paste-touch` and
`fix/round-018k-runner` (their patches on main by subject), round 019h's (`integrate/0.1.9f`, with
`feature/x11-capture`, `fix/desktop-owner-1127` and `port/ladybird-next`, running in work/capture),
and `feature/gtk-leftovers` (one commit, not built), for the round after it.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): main holds every branch of 0.1.9; ahead of it are only the paused Chromium branches (`port/chromium`, `-blink`, `-gfx`) and `trial/gtk-leftovers`, whose one commit is a merge main has (`556c7a51f`).
