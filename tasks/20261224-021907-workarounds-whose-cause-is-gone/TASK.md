# Workarounds and statements in ports whose cause has been mended

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: audit,cleanup,docs,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0 (the same on round/0.1.12). Not run. Nothing is changed. Each cause was looked up in the core's code; that the port works without its workaround is to be shown when it is taken out.

## The finding
1. **Rust's std locks files** since 4 December (task 20261204-082249-std-flock; `demos/rust/toolchain/std.patch` adds the target to the five lists). Still there:
   - `demos/codex/config/installation-id.patch` and `demos/codex/launch.c:50-61`, which make Codex's installation id outside Codex because it could not lock (tasks/20261116-141316-ports-06 gives that reason);
   - `demos/rust/README.md:154`: "`File::lock` answers `Unsupported`", while line 87 says std locks with `flock`;
   - `demos/wordcraft/README.md:16`: local recovery is off because std does not lock yet. Whether it now works: try it.
2. **`ar` appends and writes an index** (`cq`, `s`: `programs/compiler.cpp:259,2086`). The four copies of the `cc` crate's patch each replace those steps by one `ar rcs` (`demos/codex/config/cc.patch:45-49` and its copies).
3. **`cc -print-search-dirs` works** since 3 December (4ae1d38eb, `programs/compiler.cpp:367`). `demos/zero-ad/Dollyfile-spidermonkey:44-47` still says it does not and passes `--with-libclang-path=/usr/lib` to avoid it.
4. **`configure` runs under Slop**: see A4-configure-answers-by-hand.
5. `libc/musl/src/process/dolly/posix_spawn.c:4-5` says a `fchdir` action chooses the child's directory; line 103 answers ENOTSUP, and `test/fixtures/process-descriptors.c:266-270` expects that. `config/zig-0.17.0-dolly-native.patch:138`
   relies on it: a Zig program that spawns with `.cwd = .{ .dir = ... }` fails. (`zig build` itself passes a path.) Mend the comment, or let libc find the directory as `vfork.c` does.
6. **Limits that are gone.** Since 3 December (328cb71a5) sockets and a process's threads are allocated as asked, and the page allows 384 thread Workers (`docs/process-model.md:46,51`). Still written, and partly acted on:
   - `demos/ladybird/ladybird-dolly.patch:2565` ("two of the kernel's 128 sockets"), `:1074` and `:1937` ("a process holds 64 threads"): a request's pipe is made late, one thread polls all connections, a page's workers are ended early;
   - `demos/lean/Dollyfile-lean-std:25-29`: only two jobs, for "the 64 threads" and the memory the Workers share. The second reason may still hold;
   - `demos/python/README.md:120` and `demos/codex/README.md:39`: "at most 32" threads a process.
7. **Ladybird: "LibWeb keeps its state once per process: one WebContent"** (`ladybird-dolly.patch:2040`, `README.md:42`), so no spare process and no site isolation. `demos/ladybird/dolly-thread-local.py:5-8` makes that state each thread's since 25 November, "so a WebContent for each tab can run beside the others too".
8. **0 A.D. does all its work on one thread**: tasks, map generation, sound, network and SpiderMonkey's helpers (`demos/zero-ad/engine.patch`, `TaskManager::Impl {}`). Written in September, when Dolly had no threads (tasks/20260923-115439-0ad-baseline:235).
   Task 20260930-100000-audit-57 closed it as wanted, "prefer simple serial semantics". What threads would gain is not measured; path finding is upstream's use of them. Worth a measurement, not a promise.

## Ways to reconcile
Recommended: 1 and 3 when those demos are next built (they rebuild nothing else), 2 with A4-rust-crate-patches-copied, the README lines at once, 5 with the next core batch. 6 and 7 when Ladybird and Lean are next built; 8 only after a measurement.

## Done when
The files named in 1 to 3 no longer hold the workaround, and Codex starts in a fresh home and keeps one id over two starts.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
