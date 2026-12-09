# Web Workers in Ladybird on Dolly

- STATUS: CLOSED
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

## The way taken (25 November, afternoon; the owner's goals: tabs, stability)

The first way, which tabs need as much as Workers do (a tab is a WebContent of its own, a second
LibWeb in the process: Ctrl+T stopped the browser at `VERIFY(!s_the)` in `EventLoopPlugin.cpp`):
- `demos/ladybird/dolly-thread-local.py`, run when the sources are staged after the patches: every
  static variable of LibJS, LibWeb, LibGC, LibRegex, LibWasm, LibUnicode, WebContent and WebWorker
  becomes `static thread_local` (321 at the pin), constants of plain types, `constexpr`, signal
  dispositions and class members aside.
- By hand (`ladybird-dolly.patch`): `JS::VM::s_the`, `GC::WeakImpl::the_null_weak_impl`,
  `EventLoopPlugin`'s instance and `PrivateEnvironment::s_next_id` per thread; AK's `StringData`
  and `Utf16StringData` count references atomically, and the two FlyString tables take a lock, a
  found entry only while its string lives, and an entry is removed only by its own string;
  `Core::ResourceImplementation` and `platform_init`'s paths keep the first helper's.
- `Worker` and `SharedWorker` are no longer refused.

Measured with that package (25 November, 15:00 to 15:45, the round running beside it):
- It builds as it is (321 statics per thread, the AK and singleton changes), and the window,
  headless and amy tests pass in both browsers.
- A page's Worker answers its message (the page turns green): in Firefox, and in Chromium twice in
  three; each Worker is a helper of its own, about 13 more pipes (three IPC connections, two pipes
  at each end, and its event loop's), and the kernel's table held 64 for the whole session: the
  probe's third Worker page stopped Ladybird at `pipe2: Too many open files in system`
  (`TransportSocket.cpp`), and a second tab (a WebContent's four connections) did the same. The
  coordinator raised the kernel's tables to 512 pipes and 512 sockets (`integrate/0.1.9b`
  `e8ee6c423`, in the round of 25 November); the Worker and three-tab steps of the window test
  (`build/ladybird-evidence/ladybird-window-browser.tabs.mjs`) wait for it.
- A Worker's or a tab's helper ends by `Core::Process::terminate_immediately` when its connection
  closes (`die()` in WebContent, WebWorker, ImageDecoder and Compositor): `_exit`, the whole
  browser, on Dolly. On Dolly a helper's `die()` now quits its own event loop instead, so its
  thread ends without the browser.
- A closed Worker's pipes stay: the Worker probe (`bin/worker-probe.mjs`, the Worker page loaded six
  times in one tab) still stops at the third load on `pipe2`, with that change as without it. A
  process's end closes everything it holds; a helper thread's end closes only what its `main`
  owned. Its connections to the RequestServer and the ImageDecoder belong to per-thread singletons
  (`ResourceLoader`, `ImageCodecPlugin`) that are never destroyed, and the UI keeps its end of the
  helper's connection in its process list until a `SIGCHLD` that a thread never sends. About ten of
  a Worker's thirteen pipes, so, stay with each closed Worker (and with each closed tab's
  WebContent). Next: a helper thread's end shuts down its singletons' connections, and the UI
  forgets a helper whose connection closed.
- The cost, Octane's first six and the DOM page alternating with the package before it in one
  Chromium (`bin/bench-ab.mjs`, `af2ac72b2`'s package on 9065): 706, 739, 715, 535 against 731,
  751, 698, 559; 288, 209, 236, 279 ms against 281, 213, 250, 269: none to measure.

## A closed helper's descriptors (25 November, evening)

On Dolly, `ladybird-dolly.patch` now ends a helper as a process would end:
- **Connections:** a helper thread's end closes the transports of the connections its thread
  made, its singletons' too (`IPC::ConnectionBase::close_connections_of_this_thread`).
- **Process list:** the browser drops the helper from its process list
  (`Application::helper_thread_exited`, as a `SIGCHLD` would).
- **Pipes:** a closed transport frees its pipe, and the I/O thread tells the reading thread of
  messages by a deferred invocation instead of a second pipe: one pipe per connection end, not
  two.

With that package, the Worker probe's six loads of one Worker page in one tab:
- Loads one to five turned green, in Chromium and Firefox (the package before it stopped at the
  third on `pipe2`).
- The sixth stopped Ladybird at `VERIFICATION FAILED: rc == 0` (`LibThreading/Thread.cpp:125`):
  `pthread_create` refused. A process holds 64 threads here, and each Worker is about ten: its own
  thread, an I/O thread for each end of its four connections, and LibGC's decommit thread.
- Two things keep them:
  - LibWeb closes a page's worker agent only when the collector finalizes it
    (`WorkerAgentParent::finalize`; `Worker::terminate` is a FIXME), so a page's Workers outlive
    it until a collection.
  - `dolly-thread-local.py` gave each thread its own `DecommitWorker`, a thread that never ends.

Next build: a document's worker agents close as it unloads (`WorkerAgentParent::close_agents_of`,
from `Document::run_unloading_cleanup_steps`), and the decommit worker stays one for the process.

## Two LibWeb threads shared their heaps' allocators (25 November, 21:30)

With `4fc1f674f`'s package, Ctrl+T ended Ladybird at `VERIFICATION FAILED: did_remove`
(`EventLoop.cpp:716`). The stack, named by the symbol map (`bin/symbols.mjs`): `Heap::idle_gc_on_timer`,
`Heap::collect_garbage`, `Heap::finalize_unmarked_cells`, `Document::finalize`,
`EventLoop::unregister_document`. One thread's collector finalized a document of another thread.

The cause: a GC type's allocator (`GC_DECLARE_ALLOCATOR`, about 980 types) is a class's static member,
which `dolly-thread-local.py` leaves as declared. Every thread's heap allocated from the same type
allocators and their blocks. Each allocator registers with the first heap that allocates from it, and
that heap's collector sweeps the blocks with every thread's cells in them. Any two LibWeb threads, two
tabs or a page and its Worker, could free each other's live cells.

Next build: on Dolly a type's allocator is `thread_local` (`CellAllocator.h`). A thread's allocators,
and the chunks of blocks they hold, go when it ends (`BlockAllocator`), and a chunk is 64 KiB there, not
2 MiB, since each thread now has one per type it allocates. Also: WebContent and WebWorker drop their
client and collect before their thread ends, so their documents go while their event loop does.

## Chromium's "load 4: no answer" (26 November): a lost key, not a Worker

The Worker probe once saw a load whose page never turned green in 60 s, in Chromium. Thirty loads of
the probe page on 9065 (b8be75569's packages), each from a grey page: 27 green within 0.7 s, and 3
whose address had lost its first letter ("ttp://127.0.0.1:.../worker.html?8"), Ladybird's error page
on screen. Ctrl+L focuses the address bar, whose `LocationEdit::focusInEvent` selects its text on a
zero timer; the probe typed at once, 10 ms a key, and the first key went in before the selection,
which the second then replaced. The probe now waits 300 ms after Ctrl+L, as the app test does.

## Done when

`new Worker` on a page in Ladybird's window runs the worker's script and its messages reach the
page, in Chromium and Firefox, and svelte.dev's search works.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 26 November. Ladybird ships as it is in v0.1.10.
