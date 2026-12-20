# iPhone (iOS 27.3 with wasm64): Dolly gets further, then stops on an out-of-memory error

- STATUS: OPEN
- PRIORITY: 940
- TAGS: browser,mobile,memory,bug

The owner, 20 December 2026 09:37: a new iPhone OS (27.3 or so) adds 64-bit WebAssembly, which should
let Dolly run on the iPhone. Tested there: it gets further (faster), then gets stuck at an
out-of-memory error. Wanted: dev tools that reproduce the new version's errors on this machine, so the
error can be fixed here (no owner devices for tests).

## State (2026-12-20 10:00)

Reproduced on this machine. Cause: WebKit reserves every shared WebAssembly memory's maximum in
its "Primitive Gigacage", a fixed address budget per process (Workers share it): 64 GiB on desktop
WebKit (less a slide of up to 4), 16 GiB on iOS (bmalloc/Gigacage.h: `hasCapacityToUseLargeGigacage`
false on IOS_FAMILY; less a slide of up to 0.25 GiB and the page's other typed buffers;
JavaScriptCore/runtime/BufferMemoryHandle.cpp `tryAllocateGrowableBoundsCheckingMemory`). Dolly asks a
fixed 16 GiB for the kernel (`host/runtime/runtime.mjs`, `maximum: 262144n`) and each process's full
maximum (`page/process-worker.mjs` `reservedMemory`, which retries a refusal for 5 s but never asks
less), so on an iPhone the kernel's memory alone cannot fit: "FATAL / Out of memory" at once.

Measured in WebKit 27.2 (Playwright 1.66.1's build 2413; 1.67's alpha is 27.2 too; Apple ships no
Linux 27.3): memory64 validates and instantiates; shared i64 memories fit until 63.5 GiB of maxima
(63 of 1 GiB, 15 of 4, 7 of 8, 3 of 16), then `RangeError: Out of memory`. Neither a cgroup memory
cap nor a sysinfo(2) shim changes it: it is address space, not RAM. With the iPhone ballast (below)
15.75 GiB are free: 8 GiB fits, 16 GiB does not. Published v0.1.10 there: "FATAL / Out of memory"
in 0.2 s. Without the ballast (desktop Safari's budget) v0.1.10 boots its kernel, then every
process is refused ("dolly: process 102 was refused: Out of memory", entry exits 126), after 72 s of
5 s retries: desktop Safari fails too.

Tools, in work/ios-webkit (not in the repo):
- WebKit 27.2: `npm install playwright-core@1.66.1` there, `npx playwright-core install webkit`
  (~/.cache/ms-playwright/webkit-2413); Ubuntu 22.04 lacks five of its libraries: libevent-2.1-7,
  libgstreamer-plugins-bad1.0-0, libavif13, libgav1-0, libyuv0, fetched with `apt-get download`
  (no sudo), unpacked, copied into webkit-2413/minibrowser-wpe/sys/lib (its wrapper replaces
  LD_LIBRARY_PATH); run with PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=1.
- `ios-cage.js`, an init script that reserves ballast so the page's process keeps the iPhone's
  15.75 GiB; `boot.mjs URL [SECONDS]` boots a page (IOS_CAGE=1 for the iPhone), prints status, boot
  log, console and peak RSS, writes screen.png and console.log; `cage.mjs` and `reserve.mjs` measure
  the budget; `static.mjs` serves work/rc019/published on 9175 (unit ios-webkit-serve).

Fix, after the 0.1.11 candidate (round 20 runs; page-side, no image rebuild):
1. The kernel's memory: the largest maximum, from 16 GiB down by halves, that the browser reserves
   with room left for processes (the import's 16 GiB stays its declared maximum).
2. `reservedMemory`: a refused reservation asks half, down to the initial size (the program's malloc
   meets ENOMEM at what it was given), as a threaded process's refused grow already does.
3. The supervisor's memory budget (beside Chrome's 62 memories a page) counts the address budget.
4. The supervisor logs `detail.stack` only: WebKit's (and Firefox's) stack lacks the message.
5. WebKit with ios-cage.js as a test browser, so this stays fixed (the repo's Playwright 1.63 pins
   WebKit 26.6; 1.66.1 has 27.2).

10:13: the approach proved on a patched copy of v0.1.10 (work/ios-webkit/site, served on 9176 by unit
ios-webkit-poc; the published archive untouched, its patched files are new inodes): the kernel's
memory takes the largest maximum WebKit reserves (8 GiB here), and `processMemory` halves a refused
reservation, not only a refused grow. Under the iPhone budget the default image reaches its welcome
text and prompt (shot at 150 s, work/ios-webkit/shot-150.png), slowly: each refused size waits out
the 5 s retry and each process starts from its full maximum again. The real fix learns the page's
budget once (the supervisor tracks the reserved maxima against it) and asks what fits.
The ballast (ios-cage.js) must make WebKit collect the page's heap itself: a refusal in a Worker
collects that Worker's heap only, so ballast the page dropped stays reserved; one failing 16 GiB
request after the drop does it (3 of 3 runs: a Worker then sees 15.75 GiB, 8 fits, 16 does not).
My `boot.mjs` timings were wrong at first: waitForFunction polls on animation frames, which headless
WebKit gives rarely; `steps.mjs` polls on a timer (boot in 0.4 s).
Also: installing Playwright 1.66.1's WebKit garbage-collected the repo's firefox-1543 and
ffmpeg-1011 (the cache linked only the new install) under round 20's run; reinstalled from the
repo's playwright-core, which links it. Install browsers for this only with the repo's linked.

The owner, about 10:30: shouldn't a program ask for enough memory to run, then for more, instead of asking
for too much? Measured under the iPhone budget (work/ios-webkit/unshared.mjs): memories of a 16 GiB
ceiling: unshared 100+ made (no reservation), shared 0 ("Out of memory"); an unshared one grows
from 1 MiB past 1.2 GiB on demand. Only a shared memory reserves its ceiling (it cannot move while
threads use it). So the owner's model is the unshared memory's. Proposed to the owner: 0.1.11 gets
the page-side fix (ceilings that fit the browser, measured to reach the prompt); the next core batch
gives a program without threads an unshared memory (the program ABI states whether its memory is
shared; cc chooses unshared unless -pthread), so only the kernel and threaded programs draw on the
16 GiB. The ABI's shape is the owner's decision; the page-side fix goes on meanwhile.
