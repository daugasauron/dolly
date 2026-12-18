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

The design is `tasks/20261215-135440-minimal-desktop`.

Its kernels, one source for every device (`tasks/20261217-005156-aretha-one-core`):
- `device`: a `Device`, the program's accelerator or the CPU, whichever it is: its buffers, words
  up and down, and `submit`, which runs a kernel `k[width](x, y, ...)` over a grid, a thread a
  point on an accelerator, a SIMD loop along each row on the CPU; Mojo's `DeviceContext` beneath;
- `pixels`: what kernels do to `width` pixels at once (over, mask, lane loads and stores) and the
  rectangles they lie in;
- `triangles`: a user interface's triangles, their coverage and shading;
- `shown`: a device's buffer shown, on the display or in a window, whatever the device.
Nothing above tina asks which device it runs on: [aretha](../aretha) composes these into its frame's
kernel.

Tests: [`test/bindings.mojo`](test/bindings.mojo) runs anywhere Mojo does: files, errors, the
manager's lines and a record's layout; [`test/device.mojo`](test/device.mojo) runs one kernel on the
accelerator and the CPU, results equal. `/dev/win` and `/dev/clip` themselves are tested in Dolly
by the window managers' browser tests ([`../cher/test`](../cher/test)).
