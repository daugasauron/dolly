# Modules that grant no browser authority (sockets, pty, dso, console): modules or facts of runtime@0

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,architecture,host-modules

## Closed, 5 December 2026

Decided by the owner (1 December) and done: `feature/arch-05` (`079a92f79`, the move in
`a8a0dca48`) is in main. Main has no `host/sockets` or `host/pty`; the contracts are
`abi/dolly-sockets-0.wat` and `abi/dolly-pty-0.wat` under `runtime@0`, the kernel's part
`kernel/sockets.c` and `kernel/pty.c`; no recipe declares `REQUIRES HOST sockets@0` or `pty@0`.
Round 5 built the catalog on it but `donna` and passed `test/sockets-browser.mjs`,
`test/pty-browser.mjs` and `demos/tmux/test/tmux-browser.mjs` in Chromium and Firefox
(`work/night-1201/build/round-seed5-browser.log`, `round-seed5-demos.log`). Donna's follow-up is
its `3758f9a` ("sockets@0 and pty@0 are runtime@0's now"), the commit `DOLLY_DONNA_COMMIT` pins.
The two modules' review moves to `mod-runtime`.

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules).

## What it is

Five of the 22 host modules give a program nothing of the browser: `sockets@0` (AF_UNIX only,
`host/sockets/client.c:51,79`; it cannot reach the network), `pty@0`, `dso@0`, `stack@0` and
`console@0`. They are kernel or libc facilities that a recipe opts into with `REQUIRES HOST`.
Measured over the 307 recipes: sockets is declared by 100, dso by 61, pty by 5, stack by 3,
console by none (it is the embedding's API for a program's standard streams).

The owner on 2026-11-25, about the time zone: "The normal clock is baked into the runtime right?
I want to do the same for time zone", done in v0.1.9 (`376d727db`, `timezone@0` went into
`runtime@0`). By the same measure, a local socket and a pseudo-terminal are POSIX facts of the
environment, not capabilities.

## Why each is a module

- sockets: the owner's decision of 2026-10-08 to restrict network things; at the time the
  question was whether sockets meant the network. AF_UNIX-only settles that they do not.
- pty: only terminals and multiplexers need it (tmux, the Ghostty apps); it moved into the
  kernel in v0.1.6.
- dso: dynamic loading changes how an executable is linked and what the supervisor loads.
- stack: it gates JSPI in the process Worker, a browser feature; this one has a reason of the
  boundary kind to stay apart.
- console: an embedding chooses a terminal or three pipes.

## The question

Which of sockets, pty and dso are basic facts every image has (in `runtime@0`, no
`REQUIRES HOST` row in 100 recipes), and which stay opt-in because they cost link time, seed
size or kernel memory? A module that a third of the catalog declares and that grants nothing is
close to a fact.

## What would settle it

Per module: the kernel bytes and the seed/libc change of making it unconditional (measure the
kernel Wasm with and without), and the owner's choice. The audit measured only the declarations.

## State, 1 December 2026: decided

The owner agreed ("sounds good") to move `sockets@0` and `pty@0` into `runtime@0`, as the time
zone was: neither grants a program anything of the browser. `dso@0` stays a module (it changes
how a program is linked and loaded), `stack@0` and `threads@0` too (browser resources: JSPI,
Workers). The recipes lose their `REQUIRES HOST sockets@0` and `pty@0` rows. It changes the
process-side contracts, so it goes into the next seed round.

## State, 2 December 2026: written and checked without images (`feature/arch-05`)

On `feature/arch-05` from `15db97131` (`feature/libc-seed`, the seed's own libc), for the seed
round with arch-06 step 11. Logs: `work/libc-evidence/impl/arch05-*`; scratch (my native
driver and root, runners): `work/libc-seed-scratch/arch05/`.

What moved:
- Contracts: `abi/dolly-sockets-0.wat` and `abi/dolly-pty-0.wat`, same names, versions and
  numbers, listed in `runtime@0`'s `process`. Their headers are `include/dolly/sockets.h` and
  `pty.h`; `generate-abi-constants.mjs` writes `sockets-abi.h` and `pty-abi.h` as it writes
  `image-abi.h`, without a digest, since no client records them any more. The seed holds the four
  headers at `/usr/include/dolly`, where the two packages put them.
- Kernel: `kernel/sockets.c` (was `host/sockets/kernel.c`) and openpty's OPEN at the end of
  `kernel/pty.c`, dispatched in `process-kernel.c` beside the process contract's operations; the
  kernel's own copies of the pty limits went for the contract's (`DOLLY_PTY_LIMIT` ...).
- libc: the client's calls are system calls of `syscalls.def` (socket, socketpair, bind,
  connect, listen, accept, accept4, getsockname, getpeername, shutdown, sendto, sendmsg,
  recvfrom, recvmsg, getsockopt, setsockopt) in `libc/musl/src/dolly/sockets.c`, under musl's
  own `src/network/` wrappers; sends and multi-buffer receives use a stack packet instead of the
  client's `malloc`. `openpty` is `libc/musl/src/misc/dolly/openpty.c`, which replaces musl's
  (that one opens `/dev/ptmx`); musl's `forkpty` calls it and fails at `fork`, as before.
  `interface.txt` is unchanged: every name was public already and reached a refusal.
- Gone: `host/sockets/`, `host/pty/`, `Dollyfile-libdolly-sockets`, `-pty`, the manifests'
  `requested` field and `host-modules.mjs links`, every `REQUIRES HOST` row (105 in 101 recipes),
  `USE`/`INSTALL` row (16) and `-ldolly-sockets`/`-ldolly-pty` (Makefiles, pkg-config files,
  Rust `#[link]`, Godot's SCons, Ladybird's CMake, the Ghostty patch), the "undeclared" cases.
  `test/sockets-browser.mjs` and `pty-browser.mjs` run their cases in plain `system`. amy's test
  package needs `dso@0` where it needed `sockets@0` (`nena enable dso`); the npm guide's extra
  device is `touch` where it was `pty`. Recipe pins are left stale for `update-recipe-pins.mjs`.

Found on the way, in the new libc (not arch-05's own, needed for `pty.json`): a blocking write
to a pseudo-terminal or pipe returned short when the kernel took part of it, so `pty flow` lost
bytes (`c5ba4fa71`, `write_vectors` now goes on until all is written); and `isatty` on a master
is 1, as on Linux (musl asks the size, which the kernel answers on a master), so `pty pair`
states that now. Both failed the same way on the libc of `15db97131`
(`arch05-fixtures-pty-arch06-libc.log`), whose `pty libc` also failed (no openpty).

Measured:
- Kernel, `dist/dolly.wasm` as `scripts/build.sh` builds it (a copy that skips extracting the
  pinned seed compiler, whose v0.1.9 archive has no bootstrap; `npm run build:runtime` was not
  run): 254,838 bytes before, 254,885 after (+47). Every kernel already compiled both modules'
  kernel sources (the build compiles every manifest's), so only the dispatch changed.
- libc, `libc/build-host.sh`: `libc.a` 1,571,196 bytes at `15db97131`, 1,578,134 at
  `a8a0dca48` (+6,938; that commit's message says 1,578,138, measured before `c5ba4fa71`);
  `libc.abi` changes (14 more system calls in `syscalls.def`). A program that calls none of
  them links nothing more.
- Seed: `dist/dolly.data` 112,665,914 bytes before (the image-inputs digest `5f166225…` of
  that build is the 13:40 one's, which covers the seed's bytes), 112,679,475 after (+13,561):
  the libc source's `sockets.c` grows from 379 to 10,787 bytes, `openpty.c` is 1,162, and
  `/usr/include/dolly` gains the four headers (1,769 bytes). Image inputs `e9bdab9c…`, runtime
  `bb755625…` (`arch05-build-runtime-2.log`).

Checked:
- `test/cases/sockets.json` and `pty.json`, every step after `cc`, with the fixtures built by
  the native driver on the new libc (no client, no module record), in a session of v0.1.9's
  `llvm-tablegen`, whose kernel serves both contracts: all pass in Chromium
  (`arch05-fixtures-2.log`) and Firefox (`arch05-fixtures-firefox-1.log`).
- libuv's probe from the cmake demo (stdio pipes as socket pairs, two-way and named pipes,
  children), built by the native driver without `-ldolly-sockets`, passes in v0.1.9 in
  Chromium and Firefox (`arch05-libuv-probe-3.log`, `arch05-libuv-probe-firefox-1.log`).
- tmux 3.8 with its port, libevent and libterminfo, built as their recipes build them (their
  Makefiles' paths moved under a scratch root, `nbperf` and `tic` run on the host) by the
  native driver, linked with `-levent_core -lterminfo` alone, records no module and passes the
  recipe's own check in v0.1.9, in Chromium and Firefox: a server started over a socket pair,
  a pane on a pseudo-terminal, a command typed into it, the server's end
  (`arch05-tmux-2.log`, `arch05-tmux-firefox-1.log`).
- `libc/test/session.mjs`: 64 of 64, the sockets case without a client on the new side and with
  v0.1.9's client (from the tag) on today's (`arch05-session-2.log`), and in Firefox
  (`arch05-session-firefox-1.log`); the same 64 in Chromium with the new side linked by the
  native driver (`arch05-session-native-1.log`).
- libc-test: 98 of 146 and 198 of 199, every one of the 345 programs with the status of
  arch-06's `seed-libc-test-1.txt` (`arch05-libc-test-1.txt`).
- `test:source` 460 of 479, every failure a stale pin; with the pins updated in the working
  tree only and then discarded, 479 of 479 (`arch05-test-source-pinned.log`): the recipe
  graphs lint, every image declares its host set, the docs package ships what is linked.
- `test:artifacts` 23 of 28: arch-06's four (stale pins, `dist/`'s old `system-build`) and the
  catalog in `dist/` still listing the two packages until the round rebuilds it.
- The edited Ghostty patch applies with `--fuzz=0` to the pinned tree after the core's patch.

Not checked (the round's): any image built on the new seed without the packages and flags;
the browser tests that need those images (`sockets`, `pty`, `amy`, `npm`, tmux, speech, cmake,
python, Godot, Blender, the X programs). Ghostty's recipe keeps `--search-prefix
/tmp/ghostty-prefix` with a reworded comment: whether Zig still needs it for its `-fsys`
libraries was not checked.

Follow-ups:
- Donna (`~/dev/donna`, not edited): `src/kernel.rs`'s `MODULES` lists `pty@0` and
  `sockets@0`, which no image declares now; `src/attach/unix.rs` links `dolly-sockets` under
  `cfg(dolly)`, so **the `donna` package's link fails in the round** until Donna drops that
  `#[link]` and its archive is repinned. Its runtime needs nothing new to give the two
  contracts: they import nothing, and the kernel Donna runs serves them; `dist/dolly-abi.json`
  carries their numbers under `modules.runtime` now.
- Python's `config.site-dolly` keeps `ac_cv_func_openpty=no`: with the libc's openpty, Python's
  configure for the new libc (arch-06 step 12) may take it.
- `demos/pi/data-pi` depends on `@daugasauron/dolly-host-sockets` 0.1.5 from npm (a released
  version), left as it is.
