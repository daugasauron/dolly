# iPhone (iOS 27.3 with wasm64): Dolly gets further, then stops on an out-of-memory error

- STATUS: OPEN
- PRIORITY: 940
- TAGS: browser,mobile,memory,bug

The owner, 20 December 2026 09:37: a new iPhone OS (27.3 or so) adds 64-bit WebAssembly, which should
let Dolly run on the iPhone. Tested there: it gets further (faster), then gets stuck at an
out-of-memory error. Wanted: dev tools that reproduce the new version's errors on this machine, so the
error can be fixed here (no owner devices for tests).

## State (2026-12-20 09:40)

Looking for a WebKit on Linux with memory64: Playwright 1.63 (the repo's) pins WebKit 26.6, not
installed; the system has WebKitGTK 2.50 (libwebkit2gtk-4.0). Next: a newer Playwright's WebKit in a
scratch directory (work/ios-webkit), its memory64 support checked, Dolly's page booted in it, then
iOS's limits emulated: a cap on the WebContent process's memory (iOS ends a tab over its limit) and
on its address space (a shared memory64 reserves its maximum up front).
