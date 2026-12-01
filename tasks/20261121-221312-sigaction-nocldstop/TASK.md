# sigaction refuses SA_NOCLDSTOP with ENOTSUP: GLib's child watches never fire

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: bug,libc,seed,0.1.9

Found by `20261121-050402-gtk-apps` (2026-11-21), on `feature/gtk-apps`.

## State (2026-11-21)

Not fixed: the fix is in the process library (`process/signal.c`), so it goes with a seed
round. Until then the `gtk3` package wraps `sigaction` for the programs that link it
(`demos/gtk/Dollyfile-gtk3`, "Interim too"): remove the wrapper with the `statx` one when both
are closed.

## Reproduction

Geany's Build (F9) on `x11-desktop` (2026-11-21, Chromium): the compiler ran and wrote the
program, and Geany waited for it forever, its progress bar moving.

GLib installs its SIGCHLD handler with `SA_RESTART | SA_NOCLDSTOP | SA_ONSTACK`
(`glib/gmain.c`, `ref_unix_signal_handler_unlocked`) and does not look at `sigaction`'s
result. `sigaction` (`process/signal.c`) knows `SA_RESTART`, `SA_RESETHAND`, `SA_NODEFER`,
`SA_SIGINFO` and `SA_ONSTACK`, and answers `ENOTSUP` for any other flag. So GLib has no
handler, `g_child_watch_add` never calls back, and the child stays unreaped: every GLib
program that waits for a command it started (`GSubprocess`, `g_spawn_sync`, Geany's build).

Measured with a GLib program built in `gtk-build` that starts `sh -c 'echo out; echo err >&2'`
by `g_spawn_async_with_pipes`, watches both pipes and the child, and after 4 s calls `waitpid`:

- as is: both pipes read and end; no child watch; `waitpid` then returns the child (unreaped);
- with `sigaction` wrapped to drop `SA_NOCLDSTOP`: "child watch fired, status 0", and `waitpid`
  returns -1 (GLib reaped it).

## Fix

`SA_NOCLDSTOP` asks for no SIGCHLD when a child stops. Dolly stops no child (`SIGSTOP` is
unsupported), so the flag is met by doing nothing: add it to the flags `sigaction` accepts.
`SA_NOCLDWAIT` changes what `wait` returns and stays refused.

## Done when

A test of the process library installs a SIGCHLD handler with `SA_NOCLDSTOP` and gets it called
when a child ends, where `sigaction` failed before; and Geany's build ends with the `gtk3`
package's wrapper removed.

## State (2026-11-25, night)

The libc part is in main (round 019d, `f905fd570`). The `gtk3` package's interim wrappers of `statx`
and `sigaction` are gone (`fix/core-0.1.9`), with their library, the link flags in `gdk-3.0.pc` and
Emacs's recorded `pkg-config` answer. Measured with the seed of the round 019e catalog, in Chromium:
`fstatat` and `statx` with `AT_NO_AUTOMOUNT` return 0, `sigaction` with `SA_NOCLDSTOP` returns 0 and
the handler runs when a child ends; a GIO program linked without the wrappers
(`pkg-config gio-2.0`) reads `/tmp/note.txt`'s information and its child watch fires with status 0.

Left: the round rebuilds `gtk3` and the programs that link it; then
`demos/gtk-apps/test/gtk-apps-browser.mjs` (Mousepad opens a file, Geany's build ends) in Chromium and
Firefox closes this task.

## Done (2026-11-26)

On main since round 019f's merge (`2f2e563da`): the libc part (`f905fd570`, round 019d) and the
`gtk3` package without its wrappers (`fix/core-0.1.9`). Round 019f's suites on that tree passed
`test/process-browser.mjs` (the process library's checks, `test/fixtures/fs-check.c` with
`AT_NO_AUTOMOUNT` and `test/fixtures/process-sigchld.c` with `SA_NOCLDSTOP`) and
`demos/gtk-apps/test/gtk-apps-browser.mjs` (Mousepad opens a file, Geany builds), in Chromium and
Firefox.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): in the release's fixes.
