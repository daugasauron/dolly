# What stays half done when something runs out

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,core,kernel,aretha,small,parked

## State
24 December 2026, at main 81a4fc781. Nothing is changed. All five were seen in native runs of the unchanged kernel (`work/swarm/audit/scratch-A1/k/`: `nth.c`, `limits.c`, `screen.c`), not in a browser.
No port is known to suffer from any.

## The finding
42 kernel calls, and 7 of aretha and input, were made with their first, second, third ... allocation refused, until none was left to refuse, and each failure repeated 100 times. Nearly all answer an errno and give everything back.
Beyond the two known faults (`open` in 20261224-024615, `rename` in 20261222-001023):
- **A window or a space that can't be made leaves its folder in `/dev/win` for ever.** `window_new` frees the window when its pipe can't be made and leaves the directory; `space_new` does so for every failure
  after its `mkdir`, 12 of 19 refusals (`host/aretha/kernel.c`). Nothing in the kernel names the folder any more.
- **A window that can't grow loses its picture.** `resize` empties the frame and then asks for the new size. On ENOMEM or ENOSPC the frame has 0 bytes while the window's line still says 20 by 10. This is the likeliest of the five:
  a large window asks for much at once.
- **`bind` out of memory leaves the socket's name.** The answer is ENOMEM, and the next `bind` to that path says EADDRINUSE. The cause is `open`'s: the file is made before its description. Its mend is this one's.
- **A script with nearly 1 MiB of arguments starts and dies.** `exec` admits a packet of up to 1 MiB, then `redirect_shebang` adds the interpreter, its option and the script's path without looking at the size again. With a first line of 4000 bytes and
  1,046,522 bytes of arguments: exec answers 0, the new program asks for its 1,050,525 bytes and gets E2BIG, and `start.c` traps. The old program is gone by then. Right is E2BIG from exec. With an ordinary first line only the last few dozen bytes under the limit are affected.
- **One folder nested too deep stops every save of the session.** Folders whose whole path is over 4095 bytes can be made with `mkdir` and `cd`, as on Linux. While they are there, a save fails with ENAMETOOLONG
  (`collect_tree`, `host/snapshot/kernel.c`), for the whole session. `prune_path` in `kernel/system-snapshot.c` has the same limit for a build (read, not run). What the page then tells the user was not looked at.

## Ways to reconcile
1. Recommended: with the next kernel batch. `rmdir` on the failure path of the two aretha functions; in `resize` give the old size back; count the bytes in `redirect_shebang`; for the save, name the path in the message, since the format's limit stays.
2. Leave them, and have the native test (A1-modules-native-test) name them as known.

## Done when
`nth.c`'s cases give no line but the known ones, exec answers E2BIG for the script above, and a refused save names the folder.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
