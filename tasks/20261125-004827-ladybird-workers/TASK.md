# Web Workers in Ladybird on Dolly

- STATUS: OPEN
- PRIORITY: 110
- TAGS: ladybird,port

The owner's bar for Ladybird (2026-11-25): "The only limitation is CORS, it's a big one but
everything else should just work." Workers are part of everything.

On Dolly the browser's helpers (WebContent, RequestServer, ImageDecoder) are threads of one process
(`LibWebView/Process.cpp`, `start_helper_thread`), and a page's `new Worker` asks for a WebWorker
helper, which would be a second LibWeb in that process. Its start installs the event loop, font and
image codec plugins and calls `Web::Bindings::initialize_main_thread_vm`, whose first line is
`VERIFY(!main_thread_vm_ptr())`: the page's VM is already there. svelte.dev starts a search worker
on mount (`_app/immutable/chunks/DjaGJyw9.js`) and stopped once in Firefox at
`VERIFICATION FAILED: m_ref_count > 0` (the site list, `2515bdc29`). Until this task is done,
`Worker` and `SharedWorker` throw `NotSupportedError` on Dolly (`LibWeb/HTML/Worker.cpp`,
`SharedWorker.cpp`): a page goes on without its worker instead of the browser stopping. svelte.dev,
so, shows its own "Yikes! Something went wrong" page in the window (most likely its search worker
refused; not confirmed), where react.dev, htmx.org and danluu.com draw.

## The two ways, sized from the pin's source (25 November, not built)

1. **A second LibWeb in the process, per thread.** What a WebWorker thread shares with WebContent's
   today: `NeverDestroyed`, `Singleton` or `s_*` globals, about 92 in LibWeb, 37 in LibJS, 8 in
   LibGC, 15 in LibUnicode, 9 in LibGfx, 15 in LibCore (counted by name, so a floor), and about 100
   function-local static containers in LibWeb, LibJS and LibGC (`MediaControls.cpp` 9,
   `ARIA/RoleType.cpp` 8). Each has to be per thread (as `FontDatabase` and the event loop manager
   already are in the patch) or safe to share. Beneath them AK's strings are shared by design:
   `StringData` is `RefCounted` (not atomic) and `FlyString`'s table (`AK/FlyString.cpp`) has no
   lock, so two LibWebs in one memory race on every interned name (tag names, property names)
   unless the count is atomic and the table locked, on Dolly. Patch size: a few hundred lines
   across AK, LibJS, LibGC and LibWeb, each a race found by running; no core change.
2. **A WebWorker helper in a memory of its own** (a Dolly process: the same binary, started for
   that helper), talking to WebContent over Dolly's sockets. What it needs that Dolly lacks:
   - descriptor passing between processes. The kernel has no `SCM_RIGHTS`; LibIPC sends
     descriptors as numbers, which today works only because the helpers share one table.
   - shared memory. An `AnonymousBuffer` is one mapping per file in the process
     (`LibCore/AnonymousBuffer.cpp`); between memories a `MAP_SHARED` mapping is a copy, read at
     `mmap`, written back at `msync` or `munmap` (`process/mmap.c`), so a writer's bytes reach a
     reader only through an `msync` before the message.
   The memory cost is a second instance of the 189 MB program (its code compiled again or
   shared) and its heap. The kernel interface change (descriptor passing) is the owner's decision.

## Done when

`new Worker` on a page in Ladybird's window runs the worker's script and its messages reach the
page, in Chromium and Firefox, and svelte.dev's search works.
