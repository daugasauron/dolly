# A spawn costs 3.5 ms in Chrome and 5 ms in Firefox, nearly all of it a fresh Worker: 19 to 40 times native

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: audit,performance,core

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, performance). Measured on the served
v0.1.9 (`127.0.0.1:9045`), headless, Chrome 156 and Playwright's Firefox; scripts and logs in
`work/audit-1201-evidence/perf/`.

## What was measured

- `/bin/true` in a loop of 300 in Slop: 3.51 ms a spawn in Chromium (3.47 to 3.95), 5.04 ms in
  Firefox; Slop's `time` and the page's clock agree (`spawn-chromium.log`, `spawn-firefox.log`).
  The same loop natively on this host: dash 0.13 ms, bash 0.18 ms (`native-summary.txt`; another
  machine layer, an order-of-magnitude yardstick only).
- On 2026-11-04 the same was 6 and 11 ms: improved by about half.
- The executable's size makes no difference: 3.6 to 4.6 ms for programs of 19 to 272 KB
  (`spawn-size-chromium.log`).
- A Chrome trace of 100 spawns (`trace-spawn.json`, `trace-spawn-summary.txt`): each process
  Worker is busy about 3.2 ms, of which parsing and compiling the 26 KB
  `dolly-process-worker.mjs` bundle again in each Worker is about 1.1 ms, one full garbage
  collection per Worker 0.38 ms, receiving its configuration and instantiating 1.1 ms. The
  browser process spends another 1.9 ms a spawn creating the Worker and loading its script, the
  page's main thread 0.9 ms.

## Why it is so

AGENTS.md, Runtime model: "Ordinary commands run in fresh private Wasm memories", one Worker per
process, and "Prefer simple serial semantics over multiprocessing or performance machinery." A
fresh Worker per process is the simple model and what makes forced termination safe. The module
cache already removes compilation of the program; what is left is the Worker itself.

## What it costs

A configure script or a Make build is thousands of spawns: 10,000 spawns are 35 to 50 s of
Worker creation. Slop's six compiled-in utilities exist because of this cost (FFmpeg's configure
went from 331 s to 19 s).

## The question

Is 3.5 to 5 ms a spawn accepted as the price of the simple model, or is a Worker kept warm for
the next process (a pool of one: created ahead, never reused after a process ran in it) within
"simple"? A reused Worker would not be; a pre-created one changes no semantics.

## What would settle it

Measure first: the round trip of an empty `blob:` Worker in the same page (the floor the browser
sets), and `--js-flags=--trace-gc` in a process Worker to see why each one collects (unchecked
guess: the shared memory64's 8 GiB maximum counted as external memory). If the floor is near
3 ms, nothing in Dolly's code is the cost and only pre-creation helps.

## State, 1 December 2026

The owner: no Worker made ahead ("No, I prefer simplicity"; measured in `mod-runtime`: 3.46 to
1.91 ms in Chrome, 5.01 to 2.57 ms in Firefox, not merged). What stays open is the part of a
spawn that is Dolly's own and adds no machinery: the floor of an empty `blob:` Worker in the
same page, and why each process Worker compiles the 26 KB bundle again (1.1 ms) and runs a full
GC (0.38 ms).

## Closed, 2 December 2026: the floor is the browser's

Measured (`work/evidence-2026-12-02/perf01/`: a page that starts 30 module Workers one after
another and times `new Worker` to the Worker's first message; headless, Chrome 138 and Firefox
153): an empty module Worker takes 2.4 ms (median) in Chrome and 4 ms in Firefox. The process
Worker's 26 KB bundle in its place: 2.5 ms and 4 ms. From a `blob:` URL, as Dolly starts it,
or from the same bytes at a cached HTTP URL: the same in Chrome (2.5 against 2.5 ms; V8's code
cache gains nothing measurable), slower by URL in Firefox (5 against 4 ms). So the bundle's own
compile adds about 0.1 ms to a spawn's Worker start (the audit's 1.1 ms of compile overlaps the
Worker's startup in its trace rather than adding to it), and the rest is the browser's empty
Worker, which only a Worker made ahead would hide: the owner chose simplicity. The full GC
(0.38 ms) was not measured here; it is the browser's to schedule.
