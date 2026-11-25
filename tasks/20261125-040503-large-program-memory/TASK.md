# A large program is held three times while it starts: the kernel's file, V8's copy of the bytes, and the sandbox

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: core,memory,0.1.9

Measured by the Ladybird agent (2026-11-25, `port/ladybird` `de8c48b22`'s task). The setup: Chromium, a
default session, Ladybird's 193 MB program on a one-screen page; the renderer is at 2.05 GB.

The program is held three times:
- as the kernel's file: 232 MB of Ladybird's package files in the kernel's 440 MB;
- as V8's copy of the bytes, in the Worker `page/process-supervisor.mjs` compiles every module of
  16 MB or more in: partition_alloc, about the program's size, plus the compiled code
  ([anon:v8], 78-152 MB);
- about 190 MB more in V8's sandbox while it starts, given back after; most likely the bytes on
  their way to that Worker, not proven.

Together that is about 0.4-0.6 GB of a browser tab.

## Done when

A large program's bytes are held at most twice while it runs (the kernel's file and V8's), each
copy measured before and after in Chromium and Firefox. Or the task says, with numbers, why a
copy must stay.

## State (2026-11-25, night, `fix/core-0.1.9`)

Measured with Dolly's compiler (`/usr/libexec/dolly/process-bin/compiler`, 96 MB, the `cc` package): a
Ladybird this tree can serve waits for the round, which rebuilds it. A cold start in a default session;
the tab's process (the browser's largest child) sampled every 100 ms, its mappings by kind from
`/proc/PID/smaps` at the peak and 35 s in; MB. Script: `build/core-fixes-evidence/bin/large-start.mjs`.

| main | Chromium (2 runs) | Firefox (2 runs) |
|---|---|---|
| idle | 487-492 | 447-448 |
| peak | 803-808 at 0.5 s: V8 sandbox 428, partition_alloc 200 | 1013-1019 at 1 s: jemalloc 625 |
| running | 606-611: V8 sandbox 279-283, partition_alloc 149-153, files 145-150 | 894: wasm-reserved 264, code 259, jemalloc 221 |

- While it runs the program is held twice: the kernel's file (in the kernel's memory: the V8 sandbox in
  Chromium, wasm-reserved in Firefox) and the engine's copy of the bytes (Chromium's partition_alloc,
  about 100 MB over idle; Firefox's jemalloc), the compiled code beside them (Firefox: 259 MB of code for
  the 96 MB program). The done-when's "at most twice while it runs" holds on main.
- The third copy is at the start only. The supervisor reads the whole program (Web Crypto's digest needs
  one copy), and for a program whose exports go into a table (`exportFunctionsByTable`) joins a second
  beside it before the first goes: Chromium's sandbox is 149 MB over running at the peak, about 1.5
  copies. Firefox's peak is its compiler's own working memory (jemalloc about 400 MB over running).

Tried, and not in: compiling a large module from the kernel's blocks once the copy read has gone, the
module's Worker streaming 4 MiB chunks the supervisor read (`compileStreaming`), or the supervisor joining
the parts from the blocks itself, the kernel holding the executable until the compile ends. Chromium's
start peak was 60 MB lower (742-746 MB at 13 s, the sandbox 65 MB over running); Firefox's unchanged
(962-1077). But `test/process-memory-browser.mjs` then failed in Chromium, both ways: four compilers in
turn kept about 92 MB more at each launch (1501 1500 1511 1513 1573 1757 1850 1941 MiB over a baseline
of 1313, where main gives 1302 1394 1395 1394 1486 1486 1396 1302). Not explained yet. Bisected once (2026-11-26): main
with only the image consumed after the compile passes the test (1373 1461 1372 1375 1375 1284 1285
1377 over 1371), so the holding is in reading the module again from the kernel's blocks or in what
the parts of the export rewrite keep, not in the kernel's hold of the executable.

Explained (2026-11-26): the extra memory is Web Crypto's. `crypto.subtle.digest` over the program
leaves a copy of it in Chromium's partition_alloc, in the supervisor's Worker (`dolly-runtime`), until
that thread's next collection, on main as well. Measured in the system image, the four compilers
launched twice each in turn, after each launch `gc()` run in every Worker one at a time (Chrome with
`--expose-gc`, Playwright's `worker.evaluate`): only `dolly-runtime`'s collection frees anything, 92-98
MB after every launch, on main and on the variant alike. With the digest taken over the program's last
4 KiB instead (a probe, not a key), no Worker frees anything and the tab is back at 889-893 MB seconds
after each launch, where main holds 1079-1087 until a collection. On main the copy is gone at the
next launch because the export rewrite's second copy is an allocation V8 sees and collects for; the
variant allocates less that V8 sees, so the copies pile up until a collection (1191 1203 1301 1395 1488
1581 then 1208, where main gives 1191 1189 1197 1203 1204 1206 1115 1115). Script:
`build/core-fixes-evidence/bin/gc-probe.mjs`.

So the copy to remove first is the digest's, then the variant's. A hash of the kernel's blocks
without a copy, `page/sha256.mjs` (the page's SHA-256 in JavaScript), takes 346-452 ms for 96 MB in
Node, where Web Crypto with its copy takes 99-116 ms: about 300 ms more at every launch of such a
program, cached or not (`build/core-fixes-evidence/bin/sha-speed.mjs`).

A second Worker for the digest does not help: the bytes come back by `postMessage`, and the buffer
Chromium makes for them is held the same way (96 MB at each launch in `dolly-runtime`, measured).

Fixed in `page/process-supervisor.mjs` (`moduleDigest`): the key is SHA-256 of the SHA-256s of the
program's 4 MiB pieces, each copied into one 4 MiB buffer that Web Crypto reads; the program's own
copy never reaches Web Crypto and goes at once (`transfer(0)`), also when the module is known. In
Node, 49-60 ms for 96 MB where the whole digest takes 61-67 (`bin/digest-speed.mjs`). Measured in
Chromium, the four compilers in turn: 1101 1103 1111 1112 1113 1113 1114 1113 MB over a baseline of
1101 (main: 1191 1189 1197 1203 1204 1206 1115 1115 over 1098), and no Worker's collection frees
anything after a launch. `test/process-memory-browser.mjs` passes in both browsers (Chromium's four
compilers: 1404 1404 1406 1407 1408 1409 1409 1409 over 1404).

The compiler's cold start with this (`bin/large-start.mjs`, `cc -x c -c - -o /dev/null`, as above):

| fix | Chromium (2 runs) | Firefox (2 runs) |
|---|---|---|
| peak | 714-715 at 0.8 s: V8 sandbox 380, partition_alloc 155 (main 803-808) | 1019-1107 at 0.7 s (main 1013-1019) |
| running | 608-610 (main 606-611) | 891-895 (main 894) |

Chromium's peak is 90 MB lower; Firefox's is its compiler's working memory, as before. The variant
(the module joined from the kernel's blocks once the copy read has gone) on top of the fix now
passes `test/process-memory-browser.mjs` but lowers nothing: Chromium 722-724, Firefox 1026-1266.
Not taken. So the third copy at the start is the module given to the compile, about 100 MB over
running in Chromium's sandbox for the 0.8 s of it: `WebAssembly.compile` copies what it is given
into the module, and the export rewrite's module exists only as that copy.

## Ladybird's tab (2026-11-26)

The round's catalog (`work/integrate-018` at `ba3714a38`, by links, its supervisor and then this
branch's), a default session, `amy install ladybird`, `ladybird --headless=manual` on a simple page
for 40 s; MB of the tab's process, one run a line (`bin/large-start.mjs`, logs in
`build/core-fixes-evidence/logs/ladybird-*.log`):

| | Chromium before | Chromium after | Firefox before | Firefox after |
|---|---|---|---|---|
| idle | 695, 700 | 699, 696 | 636, 635 | 636, 632 |
| peak | 2327 at 2.4 s, 2366 at 1.5 s | 2298 at 1.8 s, 2126 at 2.5 s | 2374, 2376 | 2366, 2384 |
| running | 1800, 1804 | 1803, 1801 | 2288, 2291 | 2289, 2287 |
| 10 s after its end | 1072, 995 | 993, 992 | 1538, 1539 | 1538, 1536 |

While Ladybird runs it is held twice, before and after: the kernel's file (Chromium's V8 sandbox,
1174-1180 running; Firefox's wasm-reserved, 1014) and the engine's (Chromium's partition_alloc,
331-336; Firefox's jemalloc, 525-527), beside its compiled code (Chromium 113, Firefox 548). The
start's third copy is the module given to the compile, for the compile's length, as measured with
the compiler above; the copy the digest left until a collection is gone. Chromium's peaks vary with
when the compile's own memory (partition_alloc 377-999 at the peak) meets that copy; Firefox's are
its compiler's.

After the program (2026-11-26, measured):

- What the tab keeps 10 s after Ladybird ends is the supervisor's module cache, and only it: 64 other
  programs run after it (the cache holds 64 modules, the oldest goes first) and the tab is back at idle.
  Firefox 635 MB idle, 1538 after Ladybird, 647 after the 64 (`js-executable-memory` 547 to 11,
  `jemalloc` 404 to 46); Chromium 704, 998, 709 (`partition_alloc` 304 to 79, `v8` code 74 to 10). The
  cache bounds the bytes of its modules (256 MiB); Firefox's code for Ladybird is 2.8 times them, so the
  cache holds about 900 MB there. A choice of the cache's bounds, not a reference kept by mistake.
  Script: `bin/evict-probe.mjs`.
- Changed (the integrator's decision): a cached module of more than 64 MiB leaves the cache 5 s after
  its last process ended, unless one starts it again by then (`largeModuleGraceMilliseconds`). Without
  the grace a build pays the 96 MB compiler's compile at every `cc` (0.4-0.5 s in Chromium, 0.6-0.7 in
  Firefox; measured with the module dropped at once). Measured (`bin/relaunch-probe.mjs`, default
  session, round 019e's catalog), before and after: 10 s after a 40 s Ladybird ended, Chromium 1025
  MB and 741 (idle 737-742), Firefox 1573 and 675 (idle 666-669); `ladybird --version` again 1 s later
  0.0 s and 0.1 s, 8 s later 0.0 s and 0.9 s (Chromium) or 1.8 s (Firefox), its first launch 0.7-1.2 s
  and 1.5-2.2 s; `cc -c` back to back 0.0 s and 0.1 s, 8 s later 0.0 s and 0.6 s (Chromium) or 1.0 s
  (Firefox). `make -j4` of 32 files in Chromium, alternating: 19.2 and 20.4 s before, 14.3 and 24.7 s
  after (the machine's load). `test/process-memory-browser.mjs` and `test/process-browser.mjs` pass in
  both browsers.
- Restoring a session digests each pack whole with Web Crypto (`streamPackagedSystemSnapshot`), so
  the buffer of `ladybird-browser`'s largest pack (184 MiB) could wait for a collection. Measured from
  the page's start, with the digest as is and taken over the bytes as they arrive (no buffer):
  Chromium ready at 0.9-1.1 s both ways, 457-723 MB at ready (the kernel's sandbox 262-444, no
  184 MiB beside it), peaks 2557-2568 and 2560-2566; Firefox ready at 1.4-1.9 s, peaks 2653-2745 and
  2717-2872. Nothing held: the buffer goes before the session is ready. Not changed. Script:
  `bin/restore-probe.mjs`, logs `logs/restore-*.log`.
