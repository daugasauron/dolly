# Workarounds and statements in ports whose cause has been mended

- STATUS: OPEN
- PRIORITY: 100
- TAGS: audit,cleanup,docs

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

## Ways to reconcile
Recommended: 1 and 3 when those demos are next built (they rebuild nothing else), 2 with A4-rust-crate-patches-copied, the README lines at once, 5 with the next core batch.

## Done when
The files named in 1 to 3 no longer hold the workaround, and Codex starts in a fresh home and keeps one id over two starts.
