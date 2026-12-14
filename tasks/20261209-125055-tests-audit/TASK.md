# Tests: each one earns its time, and testing no longer slows iteration

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: tests,iteration,audit,0.1.11

## Closed, 15 December 2026

Done: audit/tests (a35356ce7) and audit/tests-2 (7fcae172d) are merged, the GPU stage runs on three
displays in about 40 minutes for 114, and round 11n passed every stage. Left and not being worked
on: the suites on the build VM during the GPU stage, and a shorter desktop-xonotic, which is a
game's test.

## State (9 December 2026, 23:15)

Open. Two branches from the audit: `audit/tests` (merged into main, a35356ce7) and
`audit/tests-2` (worktree `work/tests-audit`, from d4675edfd, for the main session to merge), which
cuts the GPU stage. The owner, 9 December: "organize an audit of all tests. Are they adding value?
Are they too slow? etc. Testing slowing things down is the main concern right now."

### The GPU stage on three displays (`audit/tests-2`)

With the suites on the build VM a round's test time is uber's GPU stage: 114 minutes in round
10o, about 109 after the first branch. On `audit/tests-2` it takes 37 to 41 minutes:

- `demos/run-browser-tests.mjs --display=:148,:149,:150 --lock=A,B,C` (and `scripts/round.sh`,
  whose DOLLY_GPU_DISPLAY and DOLLY_GPU_LOCK are passed on as lists) runs one GPU test at a time
  on each display, under that display's lock, the longest first. The four tests that keep the
  GPU busy (local-llm, godot-flyover, deep-hedger, godot-flyover-touch) run one after another on
  the first display: two of them at once failed godot-flyover in the first run.
- Three displays: 38 min 3 s, all passed (load 4.5). Two: 53 min 47 s, all passed. The tests are
  107 minutes of work now, so three displays are its third; a fourth would be bounded by
  desktop-xonotic's 26 to 30 minutes.
- Ten stages on three displays, as a round runs them: 5 of 6 passed before round 11a's image
  builds took the machine (22:00). The one: desktop-xonotic, Left 3. A seventh, at load 18 to 19
  beside those builds, had three failures (Firefox page waits timing out in godot-flyover and
  godot-gpu, desktop-xonotic's replay) and was stopped: not a measure of the tests. Four runs on
  a quiet machine are left, Left 2. The displays :149 and :150 are stopped; a round that uses
  three needs them started (as `dolly-xvfb-148` is) and `work/gpu-149.lock`, `work/gpu-150.lock`.
- xonotic-browser: the live match quits at F10, bound to quit, once its frames are sampled, where
  the engine quit 200 s after its start: 337 s alone for 574.
- godot-flyover: the chain, the moon and the tour, the game's own logic, fly in Chrome alone:
  380 s for 582.
- desktop-clipboard: the shell fills Ghostty with a colour after the commands of Pi's desktop
  tool, which the test waits for, where it slept 30 s: 310 s for 351.
- desktop-games and desktop-airtime (`turned()` in gpu-desktop.mjs): the view's turn is looked at
  every quarter second until two looks agree, after the captured pointer has been moved until the
  view answers; it was one look half a second after the motion, which saw no turn at load 15 to 22.
- The core suite begins npm, hostile-kernel and image first (the order checked, not yet run).
- Each changed test passed in every stage it ran in: 7 stages of three displays and one of two,
  beside one or two other GPU tests each time (xonotic 8 of 8, godot-flyover 7 of 8 with the failure
  above before its lane, desktop-clipboard, desktop-games and desktop-airtime 8 of 8).

### The first branch (`audit/tests`, merged)

What it found: the tests are not what is slow, the way a round runs them is. Round 10o's test
stages took 224 minutes (suites 110, GPU 114) on a machine three quarters idle through both (4.4
and 3.2 of 16 cores busy; the GPU under 7% busy in 22 of the 26 GPU tests). Of the suites' 110
minutes, 80 were 55 demo test files run one after another, only because nobody had measured them
side by side since 13 October. Nearly every test proves something no other does; a few were not
worth their lines or their place in a round.

Done on the branch, each measured (Evidence):

- The demos' tests run six side by side, the longest first: 89 minutes became 26 min 31 s (81 of 81, beside GPU tests).
  `ladybird-app` alone runs after them (below).
- Every exit line of a test file has its seconds, so a round's log says where its time went (round
  10's had to be read from Loki).
- `desktop-gpu-window` closes its window when its steps are done and waits for gpu@0's frames to
  stop: 57 to 80 s a browser where it slept to 150 s; 20 of 20 on :148. 365 s of the GPU stage
  become about 135.
- `xonotic-browser`'s Firefox half on the GPU display repeated the headless run's software path:
  skipped there (68 s of the GPU stage).
- `ladybird-sites` (23 sites of the internet, in two browsers) is run on demand, not in a round.
- `ladybird-window` waits for its page to be idle before the wheel: 20 of 20 alone, 3 of 3 side
  by side (it failed so in Firefox beside three tests: the wheel scrolled nothing).
- `desktop-browser` sends Enter once its pasted command shows (the X desktop work's finding:
  Firefox under load, the paste came after the Enter): 20 of 20 at load 8 to 22.
- Removed: the `recipes.test.mjs` of javascript, python, slopyard and studio and two of pi's three
  tests, which restated their recipes' rows; 163 lines less on the branch, 44 more.

A round's test stages after the branch, from these parts: suites about 49 minutes (source 0.4,
artifacts 0.6, core 21, demos 27) where 10o's took 110, GPU about 109 where it took
114: 158 minutes for 224. A round has to confirm it; that is left to the next one.

Tried and taken back: `scripts/round.sh` starting the GPU stage beside the suites (b03a9529f,
reverted in 98e46ab69). The suites then took 52 minutes beside it, and the round would have been as
long as its GPU stage. But two tests failed that pass alone: desktop-games on :148 (Firefox, as six
demo tests started beside it, load 15 to 22: "a 40-pixel move turned ClassiCube's view 0 pixels")
and ladybird-app. No flaky tests is the rule, so the stages run one after another until the first
item below is done.

Left, in the order of what it cuts (2 to 4 as they stand after `audit/tests-2`):

1. The suites on the build VM while uber runs the GPU stage (task macbook-offload: `work/vm/run.sh`):
   the round's tests take the GPU stage's 109 minutes, not 158, and uber's load stays what the GPU
   tests passed under. Every suites test is headless and needs no GPU; npm-browser needs network
   namespaces there. Or, on uber alone, once desktop-games' look waits for the view to turn.
2. The GPU stage on three displays: its ten runs on a quiet machine (below: 5 of 6 so far).
3. desktop-xonotic in Chrome: once in 7 stages its match never covered the screen as the page
   sees it (ten-4, load 3.7: the match ran its 181 s and quit, the test waited 300 s for gpu@0's
   box). The same as round 10h's "window framed", not traced: on that failure the test keeps
   neither the engine's log nor its looks. It is also the stage's longest test (26 to 30 minutes
   of the 38): its 120 s + 60 s match and two replays in each browser are the next cut.
4. deep-hedger's 200 s fit in each browser stays: nothing the page can read says how far the fit
   is (dh-gui holds the terminal, and gpu@0 posts its counts with frames, which a compute program
   has none of). A count of dispatches posted without a frame, or dh-gui printing its iteration,
   would let the test wait for 500 iterations (about 130 s a browser); both change an image or
   the GPU Worker, so not here. xonotic-browser's `sleep 40` before its SIGKILL stays too.
   The core suite six side by side: not measured (its last measure, 13 October, gave 10%).
5. ladybird-app beside other tests: its second tab's slopshare.dev is "Unable to connect", 2 of 3
   runs, once in each browser; alone it passes. Whether that is the site, the broker or Ladybird's
   threads under load is not known. It and ladybird-window, desktop-browser, system-monitor and
   go-browser load sites of the internet in a round (slopshare.dev, danluu.com, lite.cnn.com,
   react.dev, karpathy.github.io, html.spec.whatwg.org, proxy.golang.org): fixtures behind
   `redirectFetch` would keep a round off the network.
6. libc-test runs musl's 690 programs in both browsers (422 s) against one expected list: one
   browser would halve it, once the two are shown never to differ.
7. test/theme-browser: Firefox took 205 s once alone today (47 s in round 10o, passed); not looked at.
8. From no-flaky-tests (closed on main, its leftovers here): desktop-games, desktop-clipboard, local-llm and
   photocraft-gpu now have their 10 of 10 alone in each browser on :148. Not done: the GPU tests that
   did not fail in round 10, 10 runs each (some 14 hours of :148). Each demo test ran 4 times today
   side by side (the failures are above), the core suite once (all passed, beside the GPU stage).
   Then three rounds with no rerun, and a GPU stage under 60 minutes (item 2).

New on main since the branch: `demos/desktop/test/desktop-window-browser.mjs` (the resize border,
AltGr+W, Ctrl+Alt+W; 10 of 10 a browser there). Headless, so it joins the side-by-side run unasked.

## Where round 10o's time went

`build/round-seed10.log` in work/night-1201 and Loki's time of each file's exit line (8 December,
20:20 to 00:06):

| Part | Minutes | How it ran | After the branch |
| --- | --- | --- | --- |
| source (483 tests in 67 files) | 0.4 | node --test | 0.4 (475 in 63) |
| artifacts (29 tests in 6 files) | 0.6 | node --test | 0.6 |
| core browser suite (65 files, Chromium then Firefox) | 21 | four files side by side; 91 minutes of tests | 21 |
| demos: 27 files of the 11 demos measured in October | 9 | four side by side | 27 for all 81, |
| demos: the other 55 files | 80 | one after another | six side by side |
| GPU stage: 4 core files, 26 demo files | 114 | one at a time on :148 | about 109 |

## Verdicts

Seconds are round 10o's for the whole file, both browsers. Every file not in the first table: keep.

### Changed, or to change

| Test | Stage | s | Verdict |
| --- | --- | --- | --- |
| demos/run-browser-tests.mjs (the runner) | suites | 5340 | speed up: done |
| ladybird/ladybird-sites | suites | 70 | out of rounds: done. A survey of the internet, not a test of Dolly |
| desktop/desktop-gpu-window | gpu | 365 | speed up: done, about 135 |
| xonotic/xonotic, Firefox on :148 | gpu | 68 | remove: done, the headless run's repeat |
| ladybird/ladybird-window | suites | 217 | fix: done |
| desktop/desktop | suites | 238 | fix: done |
| `recipes.test.mjs` of javascript, python, slopyard, studio; two tests of pi's | source | 2 | remove: done. Each restated its recipe's rows (installs, exports, paths, host modules), which the demo's browser tests prove by installing and using them |
| scripts/round.sh | round | | speed up: suites on the VM beside the GPU stage (left 1) |
| deep-hedger/deep-hedger | gpu | 481 | speed up (left 3) |
| godot/godot-flyover | gpu | 582 | speed up (left 3) |
| xonotic/xonotic, Chrome on :148 | gpu | 574 | speed up (left 3) |
| desktop/desktop-clipboard | gpu | 351 | speed up (left 3) |
| desktop/desktop-xonotic | gpu | 1420 | keep for now; speed up later (left 3) |
| desktop/desktop-games | gpu | 134 | fix: its look at the turned view is timed (failed at load 15 to 22) |
| ladybird/ladybird-app | suites | 169 | fix: alone until its second tab's failure beside other tests is traced (left 5) |
| libc-test/libc-test | suites | 422 | speed up: one browser (left 6) |
| test/theme | suites | 81 | look again (left 7) |

### Kept

Each row's files prove what its first column says and nothing else in the suite does; seconds in
brackets. Waits: "signal" is a prompt, a file, a colour the program draws when done or a count
the page keeps; "sleeps" means fixed waits between a person's keys and looks, bounded by deadlines.
Machine: every suites row runs in any headless browser (uber or the build VM); GPU rows need :148.

**Source** (`npm run test:source`, 475 tests in 63 files, 22 s; no browser, any machine). All kept:
they cost nothing a round notices. Read by file and first test, not assertion by assertion.

| What | Files |
| --- | --- |
| The perimeter's own code: HTTP broker and policy, upload, packages, session and display transports, input and touch rings, html, audio and microphone bridges | http-broker (24 tests), http-policy, upload-transport, packages-transport, session-transport, session-file, session-recovery, display-transport, input-ring, touch-ring, html-host, audio-host, microphone-host |
| Capability and ABI allowlists (AGENTS.md asks for these) | browser-apis, host-modules, process-abi, process-descriptors |
| Recipes and the catalog: parser, graph, lint, licences, pins, upstreams | dollyfile-parser, dollyfile-graph, dollyfile-catalog, dollyfile-artifact, upstreams, source-verification, pinned-checkout, verified-fetch, preparation-cache, image-inputs, image-retention, image-build-lock, image-build-service, build-identity, seed-runtime, demos/packages, demos/rust/recipes, demos/zero-ad/recipes, demos/pi/recipes, demos/local-llm/models |
| Snapshots, packs and delivery | snapshot-packs, snapshot-reproducibility, system-snapshot-format, packaged-snapshot, static-asset, cloudflare-pages, offline-files, tar |
| Release and docs as files other tools read | site-release, npm-names, package-documentation, platform-documents |
| Programs against a native reference | slop (against Bash under sanitizers: the longest source test), commands |
| Demos' own JavaScript | javascript: file-url, janis-compatibility, janis-hash, literal-filenames, response, utf8; pi-tools; studio, studio/literal-filenames; rts: export, input, launcher, replay; classicube: agent, room; game-agent, codex-relay; 0ad-relay |

**Artifacts** (`npm run test:artifacts`, 29 tests in 6 files, 34 s; needs the built images): dolly
(22: the ABI of the kernel, libc and seed as built), zig-sdk, closed-source-agent, pi tools,
cpython, gamedev. Kept.

**Core browser suite** (65 files, each in Chromium then Firefox, four side by side: 21 min; 91 min
of tests). Kept, all: each is one module or one behaviour of the core, and its header says which.
None failed in round 10 but theme (a frame read early, fixed 91ab82e55) and dso (a real race in
the fixture's signal, fixed 38ad42ff5).

| What | Files (s) | Waits |
| --- | --- | --- |
| The perimeter under a hostile guest and kernel | hostile-kernel (453), perimeter (72), csp (29), boundary (40), http-refusals (27), image-network (64), network (135) | signal |
| The packages as a stranger installs them, offline | npm (464) | signal |
| Images: build in the page, cache, packs, inputs over 512 MB, inventory | image (293), image-input (96), image-inventory (22), pack-store (9), pack-retry (2), snapshot-stream (4), custom-session (140), default (72), amy (116), docs (4), man (12) | signal |
| Sessions: save, restore, offline, times, large file | session-save (34), session-offline (16), session-times (8), session-unsaved (27), session-without-http (6), session-large-file (41, alone: over 2 GiB) | signal |
| Processes, memory and threads | process (162), process-memory (126), ended-worker (45), threads (54), stack (50), memory-growth (33), memory-growth-notify (3), fs-growth (32, alone: 16 GiB), dso (67) | signal |
| libc and toolchain cases | core (93), cpp (20), libc (6), pty (14), sockets (8), shell (60), shell-env (6), slop (26), pager (16), timezone (68) | signal |
| Terminal, display, input | terminal (87), display (25), display-cursor (43), theme (81), input-keys (1), touch (148), console (76), indicators (30), ending (89), embedding (30) | signal, a few sleeps (terminal 4, display 5, console 5, theme 4) |
| Host modules one by one | host-modules (96), nena (76), clipboard (59), upload (51), html (48), audio (39), microphone (64), host-compute (43), gpu-indicator (28), site (9) | signal |
| On :148: gpu@0 on a real adapter, the pointer, thread Workers | gpu-render, gpu-explicit, pointer, thread-workers (124 for the four in both browsers) | signal |

**Demos, headless** (81 files after the branch; 89 min in round 10o, 25 at six side by side). Kept:
a port is the project's evidence, and each file is one program used as a person uses it.

| What | Files (s) | Waits |
| --- | --- | --- |
| A demo's packages, each installed alone and used (`amy-cases.json`) | amy-browser of chromium, classicube, cmake, codex, donna, emacs, gtk, javascript, ladybird, local-llm, mojo, neovim, pi, rust, sdl2, slopyard, tmux, tools (172), x11, xonotic, zero-ad (3 to 28 each) | signal |
| Compilers and languages built or run in Dolly | llvm (113), zig-llvm (96), rust (151), vendor-crates (33), go (92), ocaml (16), fixpoint (308), lean (180), python (252), python-data (146), javascript (98), janis-install (12), cmake (70), libc-test (422), cast-emulation (29) | signal |
| Agents against scripted providers | pi (112), ask-user (94), frontend (83), pi-session (26), pi-desktop (177), codex (53), closed-source-agent (85), studio (103), rts (536: two Pi players and replays) | signal |
| Editors and terminal programs | emacs (43), neovim (12), tmux (11), zsh (5), rclone (10), ffmpeg (17), speech (54) | signal |
| Toolkits alone on the page | sdl2 (33), sdl2-audio (43), sdl2-both (39), imgui (34), gtk4-standalone (36), gtk-standalone (27; its final file check failed once at load 27 on 24 November, never since: 3 of 3 today side by side), qt (25), fingers (3), amy-gui-alone (26) | pixels the program draws, sleeps between keys |
| The X desktop | desktop (238), desktop-category-apps (350: 14 applications from their tiles), desktop-fullscreen (76), desktop-packages (64), system-monitor (78), desktop-window (new on main) | pixels of the taskbar and frames; sleeps between keys |
| Ladybird | ladybird (48: fixture pages), ladybird-app (169: the image, tabs, bookmarks, video), ladybird-window (217: the package, redirects, render-blocking, scrolling) | pixels; live sites (see State) |
| Games and engines without a GPU | godot (16), godot-editor (84), blender (37), wine (283), xonotic (146: the software rasterizer), 0ad-engine (57), 0ad-multiplayer (243), 0ad-enet (10), 0ad-openal (3), 0ad-shaders (7), 0ad-spidermonkey (4), cyndi (473) | signal; cyndi draws a green square a check |

**Demos on :148** (26 files, 112 min in round 10o; Chromium then Firefox unless said). Kept: each is
a program on a real adapter. GPU busy is the mean over the test (nvidia-smi each second).

| Test | s | GPU busy | Waits |
| --- | --- | --- | --- |
| desktop-xonotic | 1420 | 4% | each stage ends on a colour Ghostty draws; the match itself is 120 s + 60 s |
| local-llm | 678 | 42% | signal (the model's answer) |
| xonotic (Chrome) | 574 | 7% | engine `+defer` times: 33, 62, 30, 200, 40 s |
| godot-flyover | 582 | 44% | autopilot flights of 30, 35, 80 and 100 s in each browser |
| deep-hedger | 481 | 67% | a fixed 200 s fit in each browser |
| desktop-zero-ad | 437 | 4% | two battles of a minute |
| desktop-gpu-window | 365, now 150 | 2% | was a sleep to 150 s; now gpu@0's frame count |
| desktop-clipboard | 351 | 3% | 30 sleeps, one of 30 s |
| godot-gpu | 309 | 6% | frames read back; F5 bounded at two minutes |
| photocraft-gpu | 212 | 0% | 15 sleeps between keys |
| mojo | 173 | 0% | signal |
| desktop-games | 134 | 0% | pixels and the pointer lock |
| slopyard (Chrome) | 101 | 1% | signal (each fixture's exit) |
| desktop-donna-wine 90, gridcraft-gpu 88, blender-gpu 84, godot-flyover-touch 83, 0ad-graphics 83 (Chrome), desktop-blender 72, desktop-airtime 68, desktop-donna 63, 0ad-menu 60 (Chrome), desktop-category-apps 59 (Chrome), wordcraft-gpu 48, deckcraft-gpu 43, photocraft-touch 35 (Chrome) | | under 6% but flyover-touch (25%) | pixels and frame counts, sleeps between keys |

**Not in a round**: `0ad-large-match` and now `ladybird-sites` (on demand, by the runner's list);
`craft-latency`, `desktop-latency`, `gtk-apps-latency`, `ladybird-latency`, `ladybird-crawl`
(measuring scripts, not tests); `scripts/build-snapshot-browser.mjs` (a build step).

## Evidence

All of 9 December 2026 in `work/evidence-2026-12-09/tests-audit/` (this machine only), on round 10o's images
(the branch is from main f76759da6), beside other agents' builds and tests on the 16 cores.

`audit/tests-2`, in `build/audit/t2/` (`stages.log` has a line a stage, with the load at its end):

- `n3-1.log` (three displays, before the busy lane: 38 min 44 s, godot-flyover failed: its nose
  rose 70 degrees in 3 s, not 80, beside local-llm and deep-hedger), `n3-2.log` (38 min 3 s, all
  passed), `n2-1.log` (two displays: 53 min 47 s, all passed).
- `ten-1.log` to `ten-5.log`: 41 min 14 s (load 15.7, other agents), 37 min 33 s, 36 min 51 s,
  34 min 48 s (desktop-xonotic failed in Chrome: `match-window: it did not end`), 39 min 28 s
  (load 15.8). `ten-6.log`: stopped at 25 files, three failures at load 18 to 19.
- Alone, on :149, :150 and :148 at once: `xonotic-1.log` (Chrome, 337 s), `c-flyover.log` (380 s),
  `c-clipboard.log` (311 s), `c-games.log` (desktop-games and desktop-airtime).
- deep-hedger made 740 and 700 iterations in its 200 s on three displays (840 and 700 alone).

- Round 10o's times: Loki (`{job="round"}`, the exit lines of `suites.log` and `gpu.log`), and
  Prometheus for the cores and the GPU busy through each stage and test.
- Demos side by side: `demos-4.log` (four at once, rts not yet first: 37 min 18 s, 79 of 82; the
  three were rust-browser without this tree's Codex sources, ladybird-window's wheel and
  ladybird-app), `demos-6.log` (six at once, beside GPU tests, load 12 to 19: 24 min 43 s, 81 of
  81), `round2-logs/suites.log` (in the trial: 80 of 81, ladybird-app), `demos-final.log` (the branch as it is, ladybird-app alone at the end, beside GPU tests: 26 min 31 s, 81 of 81).
  A file takes up to 1.7 times its seconds alone when six run (cyndi 473 s alone, 661 and 740 so).
- The trial of suites beside the GPU stage: `round2.log`, `round2-logs/` (15:02 to 15:54 for the
  suites: source 25 s, artifacts 37 s, core 1459 s all passed, demos 80 of 81; the GPU stage was
  stopped after desktop-gpu-window, 19 files in, desktop-games failed).
- desktop-gpu-window: `gpu-window-10/summary.log`, 10 of 10 in each browser on :148 (its seconds
  there include waits for the lock, which another agent held at times).
- ladybird-window: `ladybird-window-10/summary.log`, 10 of 10 in each browser alone (114 to 125 s).
- desktop-browser: `desktop-10/summary.log`, 10 of 10 in each browser beside the trial (121 to 152 s).
  Its first version of the wait (b03a9529f) failed every run and is in `trash/desktop-10-broken`.
- xonotic-browser on :148: `xonotic-skip/summary.log` (Chrome passed in 580 s, Firefox skipped).
- Source tests after the removals: 475 of 475.
- GPU tests repeated under the lock, beside the headless runs (`leftovers/`, `leftovers-photocraft/`):
  desktop-games and desktop-clipboard 5 of 5 in each browser (load 3 to 17), local-llm 5 of 5
  and photocraft-gpu 7 of 7 (load 1 to 11): with the hunt's runs, 10 of 10 each.

## Questions for every test

- What does it prove that no other test proves? A test that repeats another's ground, checks
  implementation spelling or wording (AGENTS.md: not wanted), or never failed for a real defect
  is a candidate to remove.
- How long does it take, alone and in a round (round logs in work/night-1201/build/, Grafana on
  127.0.0.1:3000)? Where does the time go: image boot, fixed sleeps, deadlines, rebuilds?
- Does it wait by sleeps or pixels where the program has a signal (see no-flaky-tests)?
- Which stage runs it (source, artifacts, suites, demos, GPU), and could it run on the build VM
  (task macbook-offload) or in parallel?

## Done when

- Every test file has a verdict (keep, speed up, merge, remove) with its measured time, in this task.
- The confirmed removals and speed-ups are merged, and a round's test stages take measurably less
  time than round 10o's, recorded here.
