# A program cannot ask how many bytes wait in a pipe or terminal (FIONREAD), and seven patches in five ports go round it

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,kernel,libc,compatibility

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed.

## The finding
libc's `ioctl` has no FIONREAD (`libc/musl/src/dolly/terminal.c:94` on; no mention in `kernel/`). An earlier audit saw it and left it: "a contract addition, not wanted by a program found" (tasks/20261101-074306-audit-kernel). Programs that want it have been found since:
- the `cc` crate reads a compiler's messages with it when it compiles in parallel; its patch turns that whole part off (`demos/codex/config/cc.patch`, `demos/craft/config/patches/cc-1.5.1.patch`, `cc-1.6.0.patch`, `demos/padu/config/patches/cc.patch`). FIONREAD is one of its two needs; the other is the jobserver (tasks/20260930-231102-cargo-native);
- crossterm in Codex (`demos/codex/config/crossterm.patch`);
- Emacs, twice: `emacs_cv_usable_FIONREAD=no` (`demos/emacs/Dollyfile-emacs:35`, `demos/gtk-apps/Dollyfile-emacs-gtk:46`) and a branch of the patch that sets the terminal to non-blocking instead (`emacs-dolly.patch:126-141`).

The kernel knows the number for a pipe and a local socket. The request fails with an error today, so nothing is wrong, only missing. A gain in speed must not be expected: `cc` stays serial until its jobserver works.

## Ways to reconcile
1. Recommended: one operation, or a field in the poll answer, "bytes ready", for pipes, sockets and terminals; libc maps FIONREAD on it. Kernel, process contract and libc, so every image: only in a batch that opens the contract anyway.
2. Leave it and note the ports here.

## Done when
A C program writes 5 bytes into a pipe and FIONREAD says 5, and Emacs's two answers are gone.

Closed 25 December 2026, not done: the first way of 20261225-005614-a-pipe-from-outside.
