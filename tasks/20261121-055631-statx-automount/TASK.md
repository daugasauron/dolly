# fstatat refuses AT_NO_AUTOMOUNT with EINVAL: GIO reads no file's information

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: bug,libc,seed,0.1.9

Found by `20261121-050402-gtk-apps` (2026-11-21), on `feature/gtk-apps`.

## State (2026-11-21)

Not fixed: the fix is in the seed's libc, so it goes with a seed round. Until then the `gtk3`
package wraps `statx` for the programs that link it (`demos/gtk/Dollyfile-gtk3`, "Interim"):
remove the wrapper, its library and the `sed` on `gdk-3.0.pc` when this is closed.

## Reproduction

`mousepad /tmp/note.txt` on `x11-desktop` (2026-11-21, Chromium): "Failed to open the document.
Error when getting information for file “/tmp/note.txt”: Invalid argument."

GIO's `g_file_query_info` on a local file calls
`statx(AT_FDCWD, path, AT_NO_AUTOMOUNT | AT_STATX_SYNC_AS_STAT [| AT_SYMLINK_NOFOLLOW], mask, &buffer)`
(`gio/glocalfileinfo.h`, where GLib's build finds `statx`, as it does in Dolly). musl's `statx`
gets `ENOSYS` for the system call and falls back to `fstatat` with the same flags, and
`__syscall_newfstatat` (`process/libc-adapter.c`) knows `AT_SYMLINK_NOFOLLOW` alone: `EINVAL`.
So every `GFile` query fails in every GLib program: GTK's file choosers, Mousepad, anything on GIO.

    #define _GNU_SOURCE
    #include <fcntl.h>
    #include <sys/stat.h>
    int main(void) { struct stat s; return fstatat(AT_FDCWD, "/", &s, AT_NO_AUTOMOUNT) != 0; }

exits 1 with `EINVAL`; on Linux it exits 0.

## Fix

`AT_NO_AUTOMOUNT` asks that the call trigger no automount. Dolly has none, so the flag is met by
doing nothing: `const int known = AT_SYMLINK_NOFOLLOW | AT_NO_AUTOMOUNT;` in
`__syscall_newfstatat`. `AT_EMPTY_PATH`, which GIO uses for `fstat` through `statx`, is a
separate question: it changes what the path means, and stays refused until it is implemented.

## Done when

The program above exits 0 in a test of the process library that failed before, and Mousepad opens
a file with the `gtk3` package's wrapper removed.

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
