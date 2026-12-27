# GLib cannot start a program in another directory, so each GTK application works around it alone

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: audit,gtk,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed. GLib's own rule is taken from the recipes' words and its upstream code as known, not from a run.

## The finding
GLib starts a program with `posix_spawn` only if no directory is to be set, no descriptor closed and no function run in the child; otherwise it calls `fork`,
which Dolly has not. Dolly's `posix_spawn` can set the directory (`libc/musl/src/process/dolly/posix_spawn.c:101-108`), and the kernel's spawn takes one. GLib is not told:
`demos/gtk/glib-dolly.patch` changes only `g_unix_fd_query_path`. So the applications are patched:
- Geany starts a shell that does `cd DIR && exec ...`, 33 lines (`demos/gtk-apps/geany-dolly.patch:85-125`), and leaves its own descriptors open in the child.
- libfm, for PCManFM, drops its child set-up and leaves descriptors open (`demos/gtk-apps/libfm-dolly.patch`).
- Unpatched users of `g_spawn_*` with the default flags fail: PCManFM's helpers "do not start" (`demos/gtk-apps/README.md:98`).
  mtpaint's "File Actions" (README:130) call `fork` themselves and are not helped by this.

## Ways to reconcile
1. Recommended: patch GLib once: for Dolly, take the `posix_spawn` path also with a directory (`posix_spawn_file_actions_addchdir_np`) and with descriptors to close
   (set close-on-exec, or a close action for each open one). Geany's and libfm's hunks go. Rebuilds GLib and the packages on it; no core.
2. As now, a patch for each application.

## Done when
Geany's build command runs in the file's directory without a `spawn.c` hunk, and a small GLib program does `g_spawn_sync("/tmp", {"pwd"}, ...)` with default flags.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
