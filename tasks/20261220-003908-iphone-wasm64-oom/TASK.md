# iPhone (iOS 27.3 with wasm64): Dolly gets further, then stops on an out-of-memory error

- STATUS: OPEN
- PRIORITY: 940
- TAGS: browser,mobile,memory,bug,0.1.11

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

## Design (2026-12-20 10:45, after the owner's review)

The owner, about 10:40: halving ceilings (the kernel 8, the next 4...) leaves a few programs working
and the rest with nothing; think it through and do a proper fix (push back where I disagree). Then:
could the kernel move a process to a new, larger Worker instead of growing its memory?

Measured (work/ios-webkit/grow2.mjs, grow3.mjs): WebKit grows an unshared memory by copying all of it
each time: 1 MiB steps reach 512 MiB in 53 s (437 ms a step), doubling steps reach 512 MiB in 157 ms
and 2 GiB in 639 ms; Chrome grows unshared memory in place (512 MiB in 1 MiB steps: 4 ms). Shared
memory grows in place in both. libc's sbrk (libc/musl/src/dolly/sbrk.c) grows exactly what malloc asks.

Push-back given: a running program cannot move to another Worker (an instance is bound to its memory
and its call stack is the engine's, not in memory; asyncify would cost every program); the browser
does that move for unshared memory. The count of programs in a session is not the problem (a ceiling
returns when its program ends); concurrent ceilings and start order are. Shared memory's ceiling
cannot be raised later (WebAssembly), so the kernel and threaded programs keep one, chosen once.

The fix (a core batch: libc changes rebuild every image; so 0.1.12, 0.1.11 ships without it unless
the owner holds it):
1. A program without threads (no threads@0) gets an unshared memory at its initial size, no ceiling
   reserved; the page adapts its memory import, and the imports of libraries dso@0 loads into it.
2. sbrk grows by at least the memory's current size (doubling), falling back to what was asked at
   the ceiling, so WebKit's copying stays linear.
3. libc's futex wait in a program without threads sleeps out its timeout (no other thread can wake
   it; atomic.wait traps on unshared memory).
4. The kernel's shared memory takes the largest ceiling that fits, once, at start (16 GiB desktop,
   8 GiB iPhone); threaded programs keep a shared memory and share the rest (today's halving, rare).
5. The supervisor's budget counts doubled sizes; its log keeps the message (WebKit's stack lacks it);
   WebKit in iPhone mode (ios-cage.js) joins the test browsers (Playwright 1.63 -> 1.66, WebKit 27.2).

The owner, about 10:55: important to get this decision right; wanted for the next release, fixed
properly in the kernel. 16 GiB (said 18) is more than enough for what Dolly needs: a matter of design.
The kernel asking for 8 GiB on an iPhone at once is aggressive. What matters is that programs using
threads and shared memory give it back when they finish. The budget is a limiting resource, so it
must be visible from inside a running session.
Measured then (work/ios-webkit/giveback.mjs): under the iPhone budget a Worker holding an 8 GiB
ceiling makes a second 8 GiB refused; after terminate() 8 GiB fits again within 1 ms (3 of 3; Chrome
2 ms): an ended process's ceiling returns at once, no collection needed. /proc/memory exists
(kernel/process-kernel.c: "budget", "kernel USED MAXIMUM" with the constant 16 GiB, "files",
"PID BYTES"); read by demos/desktop/system-monitor and the Pi skill.

The owner, about 11:00: 0.1.11 (it waits for this). Make the kernel's shared memory configurable so
settings can be tried without a rebuild; threaded programs get a configured default (256/512 MB)
and those that need more ask explicitly; flexible rather than one solution forced on everyone; no
impact on non-iPhone users.
Measured: threaded programs are few (system image: 1 of 91, git; python image: python), but
important (Python, git, Blender, Godot, Ladybird, the local LLMs): one 512 MB default everywhere
would cap Python on desktop, so the defaults follow the browser's budget.
libc's prlimit (libc/musl/src/dolly/identity.c) reports fixed limits today, RLIMIT_AS 16 GiB,
and refuses changes.

## Plan for 0.1.11 (2026-12-20 11:05)

1. Page: `boot(..., { memory: { kernel, threads } })` and `?kernel-memory=`, `?thread-memory=` (no
   rebuild); defaults by the browser's budget, measured at start: a large budget keeps today's
   behaviour (kernel 16 GiB, threaded programs as large as they declare), a small one (iOS) a few
   GiB for the kernel and 512 MB for threaded programs. A program without threads gets an unshared
   memory (no ceiling), its libraries' imports adapted.
2. Kernel: RLIMIT_AS per process, inherited, the threaded program's shared ceiling at exec; a
   threaded spawn the budget cannot hold waits for one to end; /proc/memory adds the budget (total,
   reserved), the kernel's real ceiling, the default limit, each process's kind and ceiling.
3. libc: prlimit real (the kernel's); sbrk grows by at least half the memory; a futex wait without
   threads sleeps out its timeout.
4. A prlimit command (Slop refuses ulimit).
5. Tests: WebKit in iPhone mode (ios-cage.js; Playwright 1.66, linked beside the repo's), a session
   that runs many programs and threaded ones in turn, the budget coming back.

## State (2026-12-20 11:29)

The owner, about 11:15: the 256/512 MB thread limit is meant as a boot parameter set only on the
iPhone, with no impact elsewhere; implement it; highest priority.

Written on fix/webkit-memory (work/webkit-memory, from round/20's caac40a82), unbuilt (round20f
runs; no builds until it ends), commits eb90d776f and 6e0ef2eed:
- page: boot()'s `memory: { kernel, threads }`, a route's ?kernel-memory= and ?thread-memory=
  (site/route.mjs); host/runtime/runtime.mjs memorySettings and kernelMemory: the kernel's 16 GiB
  where the browser reserves it (desktop: unchanged), else 4 GiB, and a 512 MiB limit for
  processes, unless set; where scarce, host/runtime/room.mjs (a Worker the page makes) measures
  the room once and ends; start() calls dolly_memory_configure.
- kernel: dolly_memory_configure, dolly_process_memory_limit, dolly_process_memory_ceiling
  (abi/dolly-supervisor-0.wat); a per-process memory_limit, inherited, set by
  DOLLY_PROCESS_MEMORY_LIMIT (include/dolly/process.h, 73); dolly_kernel_memory_maximum replaces the
  build constant in statfs, file growth and /proc/memory, which adds "shared ROOM RESERVED",
  "limit BYTES" and "PID BYTES CEILING KIND" (the System Monitor reads the first two fields).
- supervisor: a process's ceiling is min(declared maximum, its limit), at least its initial size;
  a program without threads imports an unshared memory (unshareMemoryImport, in place), and so do
  the libraries dso@0 loads into it; every program reports its heap break (crt1 exports it).
- libc: prlimit's RLIMIT_AS/RLIMIT_DATA are the kernel's (hard limit none); sbrk grows ahead by
  half; a futex wait without threads sleeps out its timeout. programs/commands/prlimit.c in
  system-build and core (the default image has it).
- docs/process-model.md, docs/embedding.md, docs/browser-boundary.md.
- tests: test/memory-browser.mjs (roomy and scarce defaults, the route's settings, prlimit and its
  inheritance, unshared memory); test/browser.mjs takes `webkit` (never by default): WebKit with the
  iPhone's room (test/fixtures/ios-cage.js). The repo's Playwright 1.63 WebKit (26.6, build 2359)
  has memory64 and shared i64 memories (measured), so no Playwright upgrade; it needs the five
  libraries in its bundle and PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS=1 on this machine.
Not in this batch: a threaded program that does not fit waits 5 s (others may end), then fails
Out of memory, as today; waiting for room needs the compiled module held across the wait.
Next, once round20f ends: regenerate the ABI constants, build the runtime and the seed, the
targeted images (system-build, core, default), then memory-browser in Chrome, Firefox and
webkit, the process and dso tests, hostile-kernel; then the core round.

The owner, about 11:35: no address parameters; hard-coded on the HTML/JS side is fine as long as a
change needs no rebuild. Done (56c96cebe): the iPhone values are `scarceMemory` in
host/runtime/runtime.mjs, which the page loads itself (module.json "host"), so a reload takes a
change; the Worker side gets them in the runtime's configuration (builds too, site/image-builder.mjs);
an embedding sets its own with boot()'s `memory`; site/route.mjs reads no query.

13:04: the targeted build in night-1201, branch round/21 = main (4465d97a3, round 20 in) + this batch
(2da80fa6e): build:runtime stopped at the seed compiler, stamped for the old process contract; the
batch only adds (DOLLY_PROCESS_MEMORY_LIMIT, three supervisor exports), so the compiler is restamped
(scripts/restamp-seed-compiler.mjs) and the Go seed (seed-archive.mjs restamp DOLLY_GO_SEED), and
others as pinning names them. The runtime built (the kernel's C compiles), generated files committed
(2bad2525d); pinning and the images default and system run (unit iphone-targeted3). The core round
then builds llvm-cc and the seeds under the new contracts and pins them: a second run from those
seeds confirms the fixed point, as in round 20.
Also on the branch: the release checklist's secrets check takes a PEM block for a key only with a
base64 body (d04c45269): round 20's candidate checklist stopped on Ladybird LibCrypto's PEM strings
in ladybird-libs; Go's listed keys are still found, Godot's three string-table entries dropped.

13:11: correction: build:runtime does not compile the kernel; dist/dolly.wasm is the pinned kernel
seed (DOLLY_SEED_KERNEL, built inside Dolly by Dollyfile-kernel). The images then failed on it:
"kernel.dolly_memory_configure is not a function". A round's first pass always runs new page code
and libc on the old kernel seed, so the batch works on one (959cbc58c): the page keeps its 16 GiB and
no limit there (refusing other settings), the supervisor limits nothing, getrlimit reports no
address limit (the old kernel answers DOLLY_PROCESS_MEMORY_LIMIT with ENOSYS). Merged into round/21
(e7ae31da6). Unit iphone-targeted4: runtime, pins, images default, system and kernel, then
pin-seed-kernel and the runtime again, so the batch's tests run on its own kernel.

13:14: the images ran on the old kernel to the first process, refused with a LinkError: the process
gate (abi/dolly-process-gate-0.wat) imports the program's memory as process.memory, shared. The
supervisor now compiles the gate for each kind (6d7fd2f02, unshareMemoryImport takes the import's
name). Merged into round/21 (0e814ba5a); the targeted build restarted.

13:35: the targeted build passed (images default, system, kernel on the old kernel seed; the
batch's kernel pinned, d6d2c3cde). memory-browser passes in Chrome and Firefox; /proc/memory and
prlimit as designed in a session. As an iPhone (webkit), memory-browser passed 6 of 10 and the
route booted 7 of 8; every failure was the emulation's, before Dolly allocated anything (page
start's one-page shared memory refused): first the ballast's dropped surplus, which WebKit gives back
only when it sweeps (fixed: the room measured from a Worker first, the ballast exact, nothing
dropped), then, still 1 in 8, a room measured in another page's process than the image's (WebKit may
start a cross-origin-isolated navigation in a new process, with another slide). So webkit stays an
on-demand check, never in the suite (browser-tests.mjs runs chromium and firefox). Fixed on the way:
the gate's unshared variant (6d7fd2f02); the room Worker ended before the runtime goes on
(bf8203f89: the snapshot load found no room while it held it). Targeted tests in Chrome and Firefox
run (unit iphone-tests).

14:28: the six tests over the batch's paths 10 of 10 each in Chrome and Firefox (memory, process,
threads, dso, process-memory, core). Round 21, 0.1.11's release round, started on c4f144259 (round/21
= main + this batch).

17:28: the owner will test on the phone over the local network before releasing (tomorrow at the
earliest). Safari isolates a page only in a secure context, so the candidate is served over HTTPS on
the LAN: work/lan-https (not in the repo) holds a local CA ("Dolly local test CA (uber)", its key
only there) and a certificate for 192.168.1.157 and uber.local; unit dolly-lan-https runs proxy.mjs:
https://192.168.1.157:9443/ forwards to the candidate on 127.0.0.1:9045 (headers kept: COOP, COEP),
and http://192.168.1.157:9444/dolly-lan-ca.crt serves the CA certificate. Checked from this machine
(200, isolation headers). Not checked from another device: ufw is active and dolly-vm sits behind
NAT. For the owner: `sudo ufw allow from 192.168.1.0/24 to any port 9443,9444 proto tcp`; on the
iPhone, open the CA link, install the profile (Settings > General > VPN & Device Management), turn
on full trust (Settings > General > About > Certificate Trust Settings), then open
https://192.168.1.157:9443/v0.1.11/ once the 0.1.11 candidate is served; remove the profile after.

The owner, about 17:35: keep the local-certificate approach for the phone test (a Cloudflare quick
tunnel was offered as simpler, declined); getting the release ready locally is the top priority.

04:25 (21 December): round 21's suites failed test/boundary-browser.mjs: its fixture creates the
runtime's Worker side without the page side's configuration, and kernelMemory destructured
undefined. Fixed (6ace0bbb6: the Worker side takes the defaults, scarceMemory among them). The fix
goes in after round 21 ends (its suites and gpu run on), then boundary-browser 10x and the round
again from seed, its images reused (unit round21b, then rc0111-chain6).
