# Area core: test/*-browser.mjs and test/*.test.mjs

Nothing below has run: `node --check` only. Expected seconds are estimates from each file's per-browser
times in the last round, less the waits, boots and builds removed. Times are both browsers together.

## For the coordinator to change first

1. `test/browser.mjs`: tests of what is in Wasm now pass `browsers: ["chromium"]` to browserTest(). Until it
   knows the option they run in both browsers, as before. In browserTest's options add `browsers`, and after
   the names are checked:

   ```js
   // A test whose claim is not the browser's names the one that shows it; another runs it only when named alone.
   if (browsers && names.some(name => browsers.includes(name))) names = names.filter(name => browsers.includes(name));
   ```
   (`names` becomes `let`). The round names both browsers, so a default would not do.
2. `test/browser-tests.mjs`, REQUIRED, two files it names are gone:
   `const hardware = ["gpu-render-browser.mjs", "gpu-starved-browser.mjs", "pointer-browser.mjs", "thread-workers-browser.mjs"];`

| file | s before | claim | verdict | what changed | s expected |
| --- | --- | --- | --- | --- | --- |
| npm | 465 | The published packages install, build, page and run as the guides write them, and nothing leaves the machine | FASTER | the older version is made by rewriting package.json in 25 or so tarballs, not by packing all again; the second browser runs only the pages, dolly-build in it, Pi's boot, the policy's admits and refusals | 290 |
| hostile-kernel | 455 | A compromised kernel makes no request, sink write or download past the policy | FASTER | the six surfaces that end a session alone, the others five at a time for the same 2 s, the records together for 8 s; a group that ends its session is taken one by one after; a failed page is not waited on 10 s more. Both browsers, same surfaces, same ledger | 210 |
| image | 150 | A build starts from the published image, reads each pack once; the image cache is atomic, bounded and survives corruption | FASTER | engine, codec and recipe cases in Chrome alone; the builds of system again (hostile capture, no metadata) in Chrome; Firefox keeps the cache and its IndexedDB; one build fewer in the reuse proof; the ENTRY sealing case is dollyfile-cases' | 95 |
| process | 142 | Lifecycle, descriptors, signals, trees, exec; Ctrl+C reaches each blocked call | FASTER | startup script, list and budget in Chrome alone; Firefox stops after trees, deadline, exec and SIG_IGN; `timeout` wraps one blocked call, not five | 97 |
| process-memory | 121 | Memory of an ended process goes at once | FASTER | 6 runs a variant for 20 (one kept process already breaks the bound), 16 compilers for 32, no second settle after each variant. Both browsers | 62 |
| network | 110 | The broker streams, bounds, times out, relays; libcurl and Git over it | FASTER | a stream of 1.5 timeouts for 3, once; Git's transport in Chrome, one protocol (v0 is upstream's), Ctrl+C once the server holds the pack in place of `timeout 5` | 58 |
| amy | 101 | Packages install, are recorded, refused and removed; another directory only through the policy | FASTER | only "another directory" (packages@0, the policy) in both; the rest in Chrome; "amy cc" folded into the main session | 46 |
| custom-session | 92 | A custom image's save, import, export, recovery | FASTER | custom images in Chrome alone; Firefox keeps named sessions, from the published image and not a rebuild | 58 |
| nena | 78 | Modules switch, a program in a call loses it, a save keeps them | FASTER | Firefox leaves out the slow stand-in provider and the bounded embedding; the late adapter answers when told | 52 |
| touch | 77 | Fingers, leases, buttons, Paste where it belongs | FASTER | the laptops in Chrome alone (media queries); a refused Paste in the phone's own session | 58 |
| terminal | 72 | The terminal's keys, selection, rendering, termios and leases | FASTER | the sleeping child sleeps 5 s for 8; its two reply variants in Chrome alone | 38 |
| image-input | 70 | A build whose input is over 512 MB | FASTER | the second build, from the cache, in Chrome alone | 52 |
| host-modules | 63 | A module a page does not give does not exist; what an executable declares | FASTER | declarations and refusals (Wasm) in Chrome alone, the images without input or display in both | 42 |
| core | 61 | The toolchain image's tools, interrupts, denied HTTP, downloads | FASTER | one browser; http@0, download@0 and Ctrl+C in Firefox: network, upload, shell, process | 30 |
| default | 53 | What people open, and composed images | FASTER | the composed images in Chrome alone | 22 |
| theme | 52 | The page's colours in terminal, popup and UI | FASTER | one popup, after the change (no 2 s of quiet); one save and download; no build for the first page | 30 |
| dso | 47 | Libraries load in the process's own Worker | FASTER | the C++ library cases and the signal host (libc's part) in Chrome alone; loading, exceptions, FFI and threads in both | 40 |
| session-large-file | 42 | A save over 2 GiB | FASTER | Recover files in Chrome alone | 34 |
| console | 42 | console@0's terminal and pipes | FASTER | one image and boot for both tests; waits for output, not 500 ms | 28 |
| shell | 41 | Line editing, IME, downloads, curl and git options, slots | FASTER | the case file and the 17-fold slot loops in Chrome alone | 26 |
| perimeter | 41 | A hostile guest's requests and sinks in five page setups | KEEP | the perimeter, both browsers, already one boot a setup | 41 |
| clipboard | 41 | clipboard@0 only on the user's act | FASTER | 6 s without a gesture for 8 (activation lasts 5) | 37 |
| ending | 39 | The page says how ENTRY ended | FASTER | SIGKILL and trap in Chrome alone | 29 |
| timezone | 38 | TZ is the browser's | FASTER | not again on the desktop's files (a demo's image, most of the time) | 4 |
| threads | 38 | Threads and their ends | FASTER | the refusal in Chrome alone | 35 |
| microphone | 37 | Capture, release, denial | KEEP | both browsers' device and prompt; two launches needed | 37 |
| display | 37 | The presenter and the input ring | MERGE | takes display-cursor's cursors, each until a key | 42 |
| session-save | 36 | Two tabs, rename, full store | KEEP | storage, both browsers | 36 |
| html | 34 | The popup loads and runs nothing | FASTER | one 2 s wait of four; "in default" in Chrome alone | 24 |
| fs-growth | 34 | ENOSPC at the ceiling | FASTER | one browser (alone: 17 s of wall) | 17 |
| upload | 32 | upload@0 and streaming download | KEEP | both browsers' files; the 2 s waits are the module's quiet | 32 |
| stack | 32 | Recursion past the browser's stack | KEEP | engine's own stacks: Firefox's 24 s is its unwinding | 32 |
| image-network | 30 | HTTP rows only narrow the policy | FASTER | one browser: the page's rule, not the browser's; perimeter and network run the policy in both | 14 |
| session-unsaved | 28 | The page asks only with unsaved changes | FASTER | the reader sleeps 3 s for 8 | 18 |
| slop | 27 | The shipped Slop on the cases | FASTER | one browser | 12 |
| ended-worker | 26 | An ended Worker leaves no mappings | KEEP | the engine's own | 26 |
| display-cursor | 26 | The page's cursors by number | MERGE | into display; no 0.4 s a cursor to miss under load. Deleted | 0 |
| gpu-indicator | 25 | The page names the adapter | KEEP | four launches, each another adapter | 25 |
| audio | 23 | Playback, quotas, autoplay | KEEP | both browsers' audio | 23 |
| boundary | 22 | Exact imports, policy before fetch, no view of kernel memory | KEEP | the perimeter | 22 |
| cpp | 21 | The C and C++ toolchain | FASTER | one browser; the native stack's depth, the browser's, is not asserted | 9 |
| memory-growth | 19 | Calls as fast past V8's old space | FASTER | Chrome alone: the flag and the claim are V8's | 9 |
| pty | 18 | Pseudo-terminals | FASTER | one browser | 9 |
| phone | 18 | A phone's keyboard, taps and zoom | KEEP | both browsers' input | 18 |
| pager | 18 | less, git and man page at the terminal | FASTER | one browser | 8 |
| host-compute | 18 | Compute without a display | FASTER | Chrome alone: Firefox headless has no adapter | 8 |
| amy-progress | 17 | amy counts what has come | FASTER | one browser | 8 |
| indicators | 15 | The indicators hide and return | FASTER | one browser | 7 |
| session-offline | 14 | A save opens with no network | MERGE | its built image is session-without-http's, so it carries that claim | 14 |
| man | 13 | Every command has a page | FASTER | one browser | 6 |
| image-inventory | 13 | Release acceptance on two images | FASTER | one browser | 6 |
| http-refusals | 13 | Refusals are told, without the query | MERGE | into embedding, one boot. Deleted | 0 |
| embedding | 13 | The page around Dolly is left alone | MERGE | takes http-refusals | 19 |
| csp | 13 | The strict policy holds | KEEP | the browser's | 13 |
| site | 9 | The site's pages and versions | KEEP | service worker isolation | 9 |
| session-times | 9 | A save keeps times | FASTER | one browser | 4 |
| sockets | 8 | Local sockets, and the exact import list | FASTER | one browser | 4 |
| libc | 8 | The libc's cases | FASTER | one browser | 4 |
| shell-env | 6 | SHELL is the image's | FASTER | one browser | 3 |
| pack-store | 6 | Packs stay, damaged ones go | KEEP | storage | 6 |
| memory | 6 | A page's memory settings | KEEP | small | 6 |
| snapshot-stream | 5 | A wrong pack never starts | KEEP | package integrity | 5 |
| session-without-http | 5 | A custom image without http@0 saves and restores | REMOVE | session-offline opens the same composed image from its save | 0 |
| docs | 4 | The docs package holds its files | REMOVE | platform-documents.test.mjs checks each row, amy-tools.json installs the package | 0 |
| pack-retry | 3 | A cut pack is asked for again | KEEP | small | 3 |
| memory-growth-notify | 3 | A late notify wakes no other growth | KEEP | small, a regression | 3 |
| nested-worker | 2 | The runtime Worker makes no Worker | KEEP | small, a Firefox regression | 2 |
| input-keys | 2 | AltGr's modifiers | KEEP | small | 2 |
| gpu-starved (gpu) | 59 | WebGPU's process stays bounded without CPU | FASTER | Firefox alone (it keeps the staging); named for chromium it returns at once | 28 |
| gpu-render (gpu) | 34 | Render, import, offscreen, lost device, on the adapter | MERGE | takes gpu-explicit and gpu-displayed: same image, one boot, three compiles | 56 |
| gpu-displayed (gpu) | 24 | No present to a hidden canvas | MERGE | into gpu-render. Deleted | 0 |
| gpu-explicit (gpu) | 15 | The explicit records | MERGE | into gpu-render. Deleted | 0 |
| pointer (gpu) | 23 | A click lands on the pixel under it | KEEP | both adapters' canvases | 23 |
| thread-workers (gpu) | 13 | 15,000 threads; Chrome with 6 GiB of data | KEEP | a regression of each browser | 13 |

## test/*.test.mjs

No change. The source stage takes 32 s of wall and the artifacts 24 s, all files side by side. Its longest is Slop's
cases against Bash under sanitizers (22 s), which slop-browser repeats on the shipped binary (12 s, kept). I read the
titles of all 48 files and about a third of the bodies; in those none tests wording or implementation spelling.
browser-apis.test.mjs reads source text on purpose: it is the perimeter's list of browser APIs and sinks.

## Totals

- Suites: 3279 s before, about 2059 s after (37% less). GPU stage: 168 s before, about 120 s after (28% less).
- Without the `browsers` option of item 1 the suites save much less.
- Files deleted: docs, session-without-http, display-cursor, http-refusals, gpu-explicit, gpu-displayed.

## The runner

- `longest`: `["npm-browser.mjs", "hostile-kernel-browser.mjs", "process-browser.mjs", "image-browser.mjs"]`.
- `alone`: keep both files; they cost about 51 s of wall now, from 76 s.
- `limit`: 4 was measured on 2026-10-13 beside a catalog build. The round's suites run beside nothing, so 6 is worth
  measuring once. Then microphone and audio, which lost blocks at 8, belong with `alone`.
- The core's GPU files use only the first display. Giving them slots, as the demos have, would run them side by side.
- Once gpu-starved can be named for Firefox alone, its early return for chromium can go.
- Outside my area: scripts/package-npm.mjs runs `npm pack` once a package, one after another. Side by side it would
  shorten npm-browser and packaging.

## To prove it (after items 1 and 2)

```sh
node test/browser-tests.mjs chromium firefox
node test/browser-tests.mjs --display=:N --lock=FILE
```

Changed beyond a skipped browser, so 10 times alone first:

```sh
for t in npm hostile-kernel image network process process-memory custom-session nena touch terminal console \
  display embedding html theme clipboard shell host-modules session-unsaved amy; do node test/$t-browser.mjs chromium firefox; done
for b in chromium firefox; do DISPLAY=:N node test/gpu-render-browser.mjs $b; done; DISPLAY=:N node test/gpu-starved-browser.mjs firefox
```

## Unsure

- network: `git clone` and `git push` at Ctrl+C are expected to end with 130. It was 124 through `timeout`; not run.
- hostile-kernel: five surfaces at once dilute each a little (one's hostile answer may skip another's call). The whole
  set still runs at once in the build Worker and without a policy. The microphone's records now run before nena's
  switches; in the last round it took none. If a group ends its session, its surfaces run alone and the test is slower.
- display: the cursor program now reads keys while it holds the display, as terminal-ui.c's `draw` does.
- console: the interrupt comes as soon as `started` is read, perhaps before `sleep` runs; 130 is expected either way.
- console: the flood is watched for 1.5 s, from 3 s: a page that held too much could pass if it took longer than that.
- npm: the older tarballs differ from package-npm.mjs's own only in how they are packed.
- One browser now shows: a rebuild's image staying its own tab's, HTTP rows narrowing the policy, and an embedding
  bounding nena. All three are the page's own JavaScript, and perimeter, hostile-kernel, boundary, network and amy's
  other directory still run in both. If you want these in both too, it costs about 45 s.
- cpp: that the larger stack holds 5,000 calls is no longer shown in Firefox; stack-browser runs there.
