# Python and Lean say a child has its own session when it has not; libc refuses, Janis refuses, five ports cut the call out

- STATUS: OPEN
- PRIORITY: 200
- TAGS: audit,core,agent-experience,libc

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
"Start this child apart, so that my end or a signal to me does not reach it" is asked by nearly every agent harness and server launcher. The answers differ:

| who | what it does | where |
| --- | --- | --- |
| Python `subprocess`, `start_new_session=True`, `process_group=0` | accepts it, does nothing ("each process leads its own session already") | `demos/python/cpython-subprocess.py:26-32`; a test asserts it, `demos/python/test/fixtures/python-process.py:327` |
| Lean `IO.Process.spawn` with `setsid` | accepts it, does nothing, same reason | `demos/lean/lean-dolly.patch:166,206` |
| libc `posix_spawn` with SETSID or SETPGROUP | ENOTSUP | `libc/musl/src/process/dolly/posix_spawn.c:87-88` |
| libc `setpgid(0,0)` | 0; `setsid` is EPERM, but succeeds in a vfork child | `libc/musl/src/dolly/identity.c:125-135` |
| Janis `detached: true` | throws | `demos/javascript/janis.js:1543-1545` |
| Go | `SysProcAttr` is empty: a program that sets `Setsid` does not compile | `demos/go/go-1.27.5-dolly.patch`, `type SysProcAttr struct{}` |
| Emacs, Codex, Padu (four calls), Alacritty in Padu, Pi's GPUI window | the call is patched out | `demos/emacs/emacs-dolly.patch:112-117`, `demos/codex/config/process.patch`, `demos/padu/config/padu.patch:1101-1213,1303`, `demos/padu/config/patches/alacritty_terminal.patch`, `demos/pi-gpui/config/pi-gpui.patch:987-992` |

The reason Python and Lean give is not true in the sense the caller means: the kernel passes a fatal signal and an end down to every descendant, and a parent's end was
seen to end its child in Chrome (task 20261223-161000-spawn-its-own-session). So a Python program that starts a server with `start_new_session=True` and exits
loses the server, with no error: success for something not done.

`swarm/core-batch` gives libc a real answer (SPAWN_SESSION for `posix_spawn` SETSID and for `setsid` in a vfork child), but on that branch
`cpython-subprocess.py` still has the old comment and does nothing. The core change alone therefore mends none of the ports above.

## Ways to reconcile
1. Recommended: with the core batch, let Python and Lean pass the new flag, let Janis take `detached`, give Go `Setsid`, and take the cuts out of Emacs, Codex,
   Padu and Pi's window where only the session is asked. Rebuilds those packages, which the core round rebuilds anyway. `process_group=0` stays
   task 20261224-020036-process-groups; until then Python should refuse it or say in its README that it is ignored.
2. Until the batch: Python and Lean refuse. More honest, but `meson test` asks for a new session and would stop working.

## Done when
A child started with `start_new_session=True` (Python), `setsid` (Lean) and `detached: true` (Janis) still runs after its parent was ended with SIGTERM.
