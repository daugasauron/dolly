# Claude Code's shell needs a child that leads its own session

- STATUS: OPEN
- PRIORITY: 50
- TAGS: core,kernel,libc,janis

- Claude Code runs `spawn(SHELL, ["-c", "-l", COMMAND], { detached: true, windowsHide: true })`. Janis refuses `detached`, and rightly: in
  Node it puts the child in its own session, while Dolly's kernel passes a fatal signal, Ctrl+C and a deadline down to every descendant.
  Accepting the option would promise a separation that does not exist. Read in the kernel's code; a probe of the signal case is queued.
- Needed: a spawn flag, "leads its own session", that the kernel, libc (`posix_spawn` with POSIX_SPAWN_SETSID, `setsid`) and then Janis respect.
  It rebuilds every image, so it goes with a core batch. Decide first what still ends such a child: closing its terminal, the deadline.
- Design and a test that needs no Claude Code: `work/swarm/index/agents.md`. `swarm/agents-claude-shell` stays unmerged.
- Seen in Chrome (agent 02, 23 December): ending a parent alone, with SIGTERM or SIGKILL, ended its child too, as read in the kernel.
- The `closed-source-agent` image has no `ps`, which Claude Code calls when it stops a command; from its code, stopping would fail there (not
  run). `Dollyfile-ps` goes in together with this.
- Decided (23 December, coordinator), on agent 09's design in `swarm/core-batch`: one spawn flag; a signal to the parent, the page's Ctrl+C and a deadline above
  do not reach such a child; a pseudo-terminal it holds does; left alone it runs until the page closes. To answer before the kernel part: what an image
  build's step does with one left behind, what Save does, and which programs of the catalogue call `setsid` today.
- Written in `swarm/core-batch` (63e09269a) with the batch's other changes: the kernel's rename and full-disk fixes, sort, grep, sed, od, tail, head, find,
  xargs, vi +LINE. The coordinator read the kernel, libc and build Worker parts. Native tests only so far; nothing built in Dolly yet.
  To prove there before a round: the session cases, 300 orphans reaped, a build step that leaves a writer, configure scripts' answers unchanged.

## Design (agent 09, 23 December; read in the code, nothing built)

**The rule.** A spawn may say that the child leads its own session. What passes down a tree of processes stops at such a child: the
child and what it starts are signalled only by name, `kill(PID)` or `kill(-PID)`, which end it and its own descendants as today. It stays
its parent's child: `wait`, SIGCHLD and `getppid` do not change.

**What still ends it:**

| | an ordinary child | one that leads its session |
| --- | --- | --- |
| it exits, or is signalled by its pid | ends | ends |
| a signal ends its parent | passes on | **lives on**, without a parent, and is reaped when it ends |
| Ctrl+C on the page's terminal (by descent) | SIGINT | **none** |
| the deadline of a program above it (`timeout`) | SIGKILL | **lives on**; a deadline of its own ends it and its tree |
| Ctrl+C or closing, a pseudo-terminal it holds at any descriptor | SIGINT, SIGHUP | **the same**, unlike Linux |
| the page closes | ends | ends |

- *The deadline* follows timeout(1), whose signal goes to a process group that such a child has left. Otherwise a program would see
  its child end for a reason that POSIX gives it no way to expect.
- *A pseudo-terminal* signals whoever holds it, and that stays. A terminal emulator starts its shell in a session of its own with that
  terminal, so leaving leaders out would leave the shell out. A child that wants none of it holds no terminal: Claude Code gives pipes and files,
  Pi pipes (its servers' errors go to a pipe unless told otherwise).
- *Left running:* a child nobody ends stays until the page closes, as on Linux. Both users guard against it: Pi closes the server's input, then
  sends SIGTERM and SIGKILL to `-PID`, and does so at its own exit; Claude Code kills the command. If Pi itself is killed, the server reads
  the end of its input. `/proc/processes` lists it.

**The smallest change.**

1. `include/dolly/process.h`: `DOLLY_PROCESS_SPAWN_SESSION = 1u << 3`. No new operation, no new field. With `FOREGROUND` it is `-EINVAL`.
2. `kernel/process-kernel.c`: `descent_depth`, the walk up the parents, stops at a process with the flag. Ctrl+C and the deadline use it already; the signal
   that ends a parent is to use it too. So are the two questions about the page's terminal: who may take the foreground (otherwise a child apart
   could take the keys from the program it left: `-EBUSY`), and what `tcgetpgrp` answers. About ten lines.
   `dolly_process_descends_from` stays as it is for the display's, input's and gpu's leases: they follow who started whom.
3. libc: `posix_spawn` takes `POSIX_SPAWN_SETSID` (now ENOTSUP). `setsid()` in a `vfork` child is remembered, and its exec is such a spawn; today it answers success
   and changes nothing, which is wrong. In any other process `setsid` stays EPERM, and `getpgid` and `getsid` stay the process's own pid.
   `dolly/runtime.h` gains one function, `dolly_spawn_flags`: the file's own `spawn_mapped`, with its last argument, made public. Existing calls stay.
4. Janis: `detached: true` passes the flag, and Janis's exit no longer kills such a child (it kills all its children today). `unref` as now.
   `process.kill(-pid)` works already.

**Not promised:** job control, `setpgid` to another group, `POSIX_SPAWN_SETPGROUP`, a controlling terminal, or a process that leaves its session after its start.

**Others who gain, each in its own package, later:** Neovim's language servers (libuv refuses `UV_PROCESS_DETACHED`), and Python's
`start_new_session=True`, which is accepted today and does nothing.

**Tests.** In `test/fixtures/process-lifecycle.c`'s manner, through `test/cases/process.json`, no Claude Code needed: a parent with a plain child and one that leads its session, each
with a grandchild. (a) SIGTERM to the parent, (b) SIGKILL, (c) the parent's deadline, (d) Ctrl+C: each time the plain pair ends and the other pair lives; then `kill(-PID)` ends that pair.
(e) The parent waits for the leader and gets its status. (f) The leader asks for the foreground: `-EBUSY`. (g) `vfork`, `setsid`, `execve`: as (a). (h) The leader's own
deadline ends its pair. Then Janis against Node: `detached`, the parent's exit, `kill(-pid)`.

**An image build.** A step's leftovers are not new: a child in the background already outlives a step that exits normally, and the page read the
image while it could write. Ending every process before the image is read (`supervisor.dispose()` in `site/build-worker.mjs`) was written, tried and taken
out again: the test with a leftover writer passed without it too, and the curl image had the same bytes either way. A heavier try (300 MB to capture beside a
program that rewrites one 30 MB file) was written and not run. No recipe in the tree leaves a program running: none starts one in the background, and Meson's
test runner, which asks Python for a session, gets none (below).

**Save.** Nothing differs for such a child: `snapshot@0` holds every process's calls while it reads the files, then lets them go on, and an opened save has
no processes at all (docs/sessions.md says so).

**Who asks for a session today** (the cached upstream sources and the ports' patches, searched for `setsid`, `POSIX_SPAWN_SETSID`, `daemon`, libuv's
and Node's `detached`, Python's `start_new_session`). The change reaches a program only through `vfork` and `posix_spawn`: a `fork` fails here.

| | on Dolly | changes |
| --- | --- | --- |
| IceWM, the programs of its menu | `vfork`, `setsid` | yes, as on Linux: they outlive IceWM. They are X clients, which end with the server |
| Emacs, a program at a pseudo-terminal | `vfork`, `setsid` | yes: the closed terminal ends it, no longer Emacs's signal |
| Emacs, any other program | the port's patch leaves the flag out | no; the patch stays, so that they end with Emacs |
| Pi's commands and servers, Claude Code's shell | Janis refused `detached` | yes, wanted. Both end them on their way out |
| Neovim, CMake | libuv's port refuses `UV_PROCESS_DETACHED` | no |
| Python, Meson | its own spawn accepts the request and ignores it | no |
| tmux, Lean, Codex, pi-gpui, xterm | the ports leave `setsid` out | no |
| Git's `gc` and fsmonitor, PCManFM's menu daemon, Wine's Unix programs, SDL's background programs, rclone's mount | `fork` | no |

None relied on ending with its parent. Read, not run: IceWM and Emacs. The round builds both, and checks them by hand:

1. IceWM, in the image of demos/desktop/Dollyfile-desktop: start xterm from its menu, end IceWM with `kill`; xterm runs on. End the X server: `/proc/processes` lists neither.
2. Emacs: `M-x shell` (a pseudo-terminal), then `kill -TERM` of Emacs from another shell, and once more with `-KILL`; `/proc/processes` lists no shell
   that Emacs started. The same with `(start-process "s" nil "sleep" "600")` with `process-connection-type` nil: gone on SIGTERM and on SIGKILL.

**Cost:** `process.h` is part of every program's identity, so this rebuilds every image, as the rest of the batch does.
Claude Code also calls `ps`: `Dollyfile-ps` goes into its image with this.

**Results** (agent 09, 24 December; one run each in Dolly, a trial kernel and libc with the flag outside `process.h`, so that no image was rebuilt for it):

- Cases (a) to (h) with 300 orphaned leaders: pass in Chrome (67 s) and Firefox (61 s). Startup script, process list and process budget: pass in Chrome.
- Janis's suite with the detached cases: passes in Chrome and Firefox.
- **Not proven:** the flag in `process.h` itself, which only a round builds (the runs used a trial definition outside it), and a comparison of configure
  results under the old and new commands, stopped before it ended.
- IceWM and Emacs: not run, as above.
