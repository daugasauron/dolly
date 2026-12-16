# tina

Dolly's library for Mojo programs, version 0. It is a library, not a program, and has no command.
Each function's documentation is its contract while the version holds; additions keep every
signature, and a change of meaning is a new version. A failed system call raises `SystemError`
with its errno and the operation.

So far, its bindings to Dolly ([`tina/`](tina)):
- files by descriptor, at offsets too, and poll (`files`);
- windows as files, `/dev/win`'s contract v0 (`windows`):
  - a program's window: its pixels, damage, requests and event records;
  - a manager's view: every window's changes and each window's records;
- the clipboard file, `/dev/clip` (`clip`);
- the page's leases a manager holds: display, input, touch, clipboard (`leases`);
- how the process ends (`processes`).

A binding enters when a second program needs it. Its C side is [`tina.h`](tina.h) and
[`tina.c`](tina.c), over libc and aretha@0's `<dolly/aretha.h>` (the `libdolly-aretha` package): a
window, its records and the clipboard, as the Mojo side has them; [`tina.test.mjs`](tina.test.mjs)
pins the two to one ABI. Its object carries aretha@0's record, so a program that opens a window
through tina records the module without naming it; the Mojo side opens a window through it too. A
program uses whitney, or SDL, which use tina. A Mojo program links it with `-Xlinker -ltina`;
SDL2 installs it. Its package:
- `tina`: `tina.h`, and `libtina.a` where cc links every client's archive.

Its compute kernels, with a CPU+SIMD path and a GPU path each as
[aretha](../aretha)'s, come later. The design is `tasks/20261215-135440-minimal-desktop`.

Test: [`test/bindings.mojo`](test/bindings.mojo) runs anywhere Mojo does: files, errors, the
manager's lines and a record's layout. `/dev/win` and `/dev/clip` themselves are tested in Dolly
by the window managers' browser tests ([`../cher/test`](../cher/test)).
