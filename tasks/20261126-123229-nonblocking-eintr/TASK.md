# A read or write that cannot wait fails with EINTR when a signal arrives

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: core,libc,signals,x11

Found by Emacs on the desktop (`20261125-124327-amy-categories`): about one start in fifteen with the
package manager open, Emacs prints `Connection lost to X server ':0'` and exits.

The process kernel answers any call of a process with a signal pending with `EINTR`, before it does
anything, so that the libc takes the signal (`process_dispatch`, `kernel/process-kernel.c`). After
the handler, the libc made a read or write again only for a handler with `SA_RESTART`; otherwise it
returned `EINTR` (`interrupted`, `process/signal.c`). Linux interrupts a call only while it waits, and
a read or write of a non-blocking descriptor never waits.

An interactive Emacs installs every handler without `SA_RESTART` (`emacs_sigaction_flags`,
`src/sysdep.c`), among them SIGALRM's for its timers, and talks to the X server through libxcb,
whose non-blocking socket's `writev` that fails with anything but `EAGAIN` shuts the connection
(`write_vec`, `src/xcb_conn.c`): Emacs's `Connection lost` follows. The likely course, not measured
in Emacs itself: a timer's signal during its start, when it writes the most, and a slower start with
the package manager's window on the server, so more signals fall in it. The X server's own handlers
are restartable or for signals it does not get (`os/utils.c`, `os/connection.c`), so it does not
drop clients this way.

The fix, on `fix/core-0.1.9-mmap`: after a handler without `SA_RESTART`, a read or write of a
descriptor with `O_NONBLOCK` is made again; one of a blocking descriptor still returns `EINTR`.

Measured with `build/mmap-evidence/fixtures/interrupted.c` of the `fix/category-apps` tree
(`bin/interrupted.mjs`): a `writev` and a `read` of a non-blocking socket pair, again and again, under
a one-millisecond SIGALRM whose handler has no `SA_RESTART`, linked with the libc of the round's seed
and with this branch's `signal.o` first, plain and `-pthread`:

| | Chromium | Firefox |
|---|---|---|
| plain, seed's libc | 300 EINTR of 56,166 calls (300 alarms) | 300 of 26,022 |
| plain, fixed | 0 of 47,926 | 0 of 24,500 |
| `-pthread`, seed's libc | 300 of 52,328 | 300 of 21,682 |
| `-pthread`, fixed | 0 of 62,778 | 0 of 24,944 |

Every alarm made one call fail before; none does now.

## Closed, 2 December 2026 (core-02)

The done-when, on main `89b03c182` (v0.1.9's seed, with `412c96075`): Emacs started 15 times from
Ghostty's shell with the package manager open and maximized behind it stays all 15 times, in
Chromium and in Firefox (`emacs-loaded.mjs` of `fix/category-apps`, from
`work/evidence-2026-11-27/category-apps/`; its window in 0.6 s, the first in 1.2 s; the log in
`work/evidence-2026-12-02/emacs-eintr/`).

## Done when

The fix is in a seed, and Emacs started 15 times from Ghostty's shell with the package manager open
and maximized (`build/category-evidence/bin/emacs-loaded.mjs` of `fix/category-apps`) stays 15 times
in both browsers.

## State, 1 December 2026

The fix (`412c96075`) is in v0.1.9's seed, measured above. Left: the done-when's 15 Emacs starts with the package manager open.
