# A large program is held three times while it starts: the kernel's file, V8's copy of the bytes, and the sandbox

- STATUS: OPEN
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

Left: Ladybird's tab before and after in both browsers (the round's catalog); then close.
