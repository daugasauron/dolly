# Release 0.1.11: the candidate from round 20

- STATUS: CLOSED
- PRIORITY: 980
- TAGS: release,owner,0.1.11

## The owner (19 December 2026, about 22:15)

"Work through the night, I'll check in tomorrow morning around 8am. Reconcile the work to start
preparing for the next release."

## Plan (22:21)

Tag, GitHub release, npm and Pages stay the owner's (docs/development.md "A release";
release-checklist.sh prints them, never runs them). Tonight, locally:

1. Round 20 (round/20 in night-1201: main with round 19, cher's pacing, batch/20, Pi 1.10.0 and the
   round's fixes) passes every stage: its 10x reruns, then compiler, lint, suites and gpu. The compiler
   stage tells whether the batch's seed changes need a second round for the fixed point.
2. round/20 into main (--no-ff); the open tasks it closes closed with their evidence.
3. CHANGELOG.md's 0.1.11 section (work/changelog-0.1.11-draft.md, with Pi 1.10.0 and the phone).
4. scripts/package-pages.sh (the sealed release) and scripts/release-checklist.sh; the candidate
   served locally for the owner to try, its URL in this task.

22:22: CHANGELOG.md's 0.1.11 (2026-12-20) is in round/20 (fae30cc17, merged d8b216a61) before the
round's next images pass, so the verdict passes on the commit that dates it (release-checklist.sh
step 1); its date is the day the owner publishes, to change with a new round's verdict if another.
After the reruns (round20-chain), work/night-2026-12-09/round20-confirm.sh runs compiler to gpu.

01:36: the reruns of what failed or what the fixes touched passed 10 of 10, all 16 (cher's eight,
the Mojo terminal, whitney's C window and ImGui, amy, terminal, npm, local-llm, local-source;
build/10x-batch20b). The compiler stage then pinned a new kernel seed and Rust seed (67a1553af, "not
yet a fixed point"): the batch's seed changes reach them, so the release round is a second run from
seed on them (round20b, from 01:34: every image, then compiler, lint, suites, gpu; about 08:30).

05:38: round20b (the second run from seed) reached the compilers' fixed point (compiler passed,
03:42), then failed suites (fallout of terminal-at-open and seed-module-headers in tests no batch
branch had run: client packages in sessions, the terminal's packs, libdolly-http's users; all fixed
and 10x) and in gpu only Donna (it still asked the kernel for dolly_display_prepare, which
terminal-at-open removed: ported in Donna's repository, fix/display-terminal b7c618112 from the pinned
17d958791, and pinned) and 0 A.D. (an ENet recipe merged under the running stage). Images again
(round20-build2), then those tests, then compiler to gpu and the verdict.

05:55: on the rebuilt images Donna's desktop tests pass (its window opens, its prompt answers), and
0 A.D.'s GPU and amy tests; dolly.artifacts.mjs 22 of 22 once the system image is proved by /bin/cc
(the terminal is display@0's, not system's). These ran once after their fix, not ten times: the
final run's GPU stage runs them again. Final run (round20c) from 05:55.

06:32: round20c's suites failed image-browser: since terminal-at-open every tab reads the terminal
(the display package) through the pack store, which keeps its three packs; the test expected a tab
to keep no packs. Fixed (9343d9474, the terminal's packs expected), 10x alone running. round20c stops
after its suites; the GPU tests that read the images rebuilt at 05:38 (desktop-donna, -wine,
desktop-zero-ad, 0ad-menu, 0ad-graphics) and zero-ad amy + artifacts run 10x alone, then the final
run from seed (images reused, ~2 h).

06:57: round20c's suites failed only image-browser (demo tests 100 passed, 37 skipped, none failed);
its fix passed 10 of 10 alone and is merged (7c90005f4). round20c was stopped in its GPU stage
(06:54). The final run (round20d, seed..gpu) starts by itself when the seven 10x tests pass.

08:11: the seven 10x tests all passed 10 of 10 (desktop-donna, desktop-donna-wine, desktop-zero-ad,
0ad-menu, 0ad-graphics on the GPU displays; zero-ad amy, dolly.artifacts.mjs). The final run
(round20d, seed..gpu on 7c90005f4) started 08:11; rc0111-chain2 packages and serves the candidate
after its verdict.

09:27: round20d's suites failed one test, test/zig-sdk.artifacts.mjs, which checked the terminal's
Ghostty bytes in the default image; terminal-at-open moved them to the display package (round20c
failed it too, missed: it reports in the node summary, not a file's exit line). Fixed (52aced8ce, the
display package checked, default without them), 10 of 10. Demo tests 100 passed, 37 skipped, none
failed. When round20d's GPU stage passes, the fix is merged and the next run (round20e) starts.

10:03: round20d's GPU stage passed (55 min); its suites failed only zig-sdk.artifacts (fixed, merged
caac40a82). round20e started 09:53, then failed every Firefox launch: installing a newer Playwright's
WebKit for the iPhone task garbage-collected the repo's Firefox build. Firefox reinstalled from the
repo's Playwright (both installs now linked), checked; round20e restarted 10:02.

10:58: round20e (restarted 10:02) passed seed..lint and failed its suites on one demo test,
pi-desktop ("the System Monitor opened by Pi's desktop tool" timed out), which ran while I ran heavy
WebKit memory experiments for the iPhone task; it passed in round20c and 20d. Stopped round20e;
pi-desktop runs 10 times alone; on 10 of 10, round20f runs the suites and gpu stages on caac40a82
(round20e's seed..lint records are of the same commit), then the candidate chain.

11:08: the owner: 0.1.11 waits for the iPhone fix (tasks/20261220-003908-iphone-wasm64-oom), done
properly in the core: configurable kernel and threaded-program memory, unshared memory for programs
without threads, a real RLIMIT_AS, the budget in /proc/memory. Round 20 (round20f) still goes into
main as the verified base; 0.1.11's release round follows that batch's core round.

12:56: ROUND 20 PASSED on caac40a82 (round20e's seed..lint, round20f's suites 11:56 and gpu 12:51;
verdict 12:52), merged into main --no-ff as 4465d97a3. rc0111-chain4 packages it as a local
candidate (work/rc0111/releases, served on 9045/4873 from work/rc0111-serve). 0.1.11 waits for the
iPhone batch (fix/webkit-memory): its targeted build starts in night-1201 once the chain is done,
then its tests, then the core round from seed (every image), then 0.1.11's packaging.

13:54: the iPhone batch's targeted tests all pass in Chrome and Firefox (15, after its packages were
built); its changed paths run 10x. CHANGELOG: 0.1.11 dated 2026-12-21 with the iPhone entry.
Unit round21 (0.1.11's release round) starts once the 10x pass: round/21 = main + fix/webkit-memory;
seed..compiler, then a second run from the seeds the first builds (the contracts only add, the
seeds were restamped), then rc0111-chain5 packages, checks and serves the candidate. Round 20's
candidate is served on 9045 meanwhile (its checklist stopped on the PEM strings, fixed in this batch).

18:27: d8 out of 0.1.11 (the owner: Chromium is paused). Round 21 was stopped in its first images
stage and restarted on f3a360f45 (the images it had built are kept); rc0111-chain5 restarted.

21:53: round 21's first run: images passed in 180 min (21:30); the compiler stage pinned the
compiler, Go and Rust seeds the round built under the new contract (93740278c; the kernel seed was
the batch's already). The second run, from those seeds, started at 21:30.

03:53 (21 December): round 21's second run: images passed (370), the compiler stage passed (the
seeds built under the new contract reproduce themselves: the fixed point), lint passed; suites and
gpu next, then rc0111-chain5.

05:32 (21 December): round 21 ended: the fixed point reached; suites failed only boundary-browser
(fixed, 6ace0bbb6), gpu only godot-gpu in Firefox (tasks/20261220-200852-godot-quit: the editor's
hang after its game, flaky since round 16e; the owner: no flaky tests). Next: its cause and fix,
both 10x, then the round again from seed (images reused) and the candidate.

07:32 (21 December): both failures fixed and merged into round/21 (be660c376): boundary-browser
(6ace0bbb6) and godot-gpu's editor quit (68c0526ff, tasks/20261220-200852-godot-quit). Unit
round21c: each 10 times alone, then round 21 from seed (images reused) and its verdict;
rc0111-chain7 packages, checks and serves the candidate after it.

07:42: Codex's release audit (/home/daug/dev/auto/codex/audit/for-release.md; the owner authorized
it). Taken: npm, in scope (dolly-build ships in npm; the interview persona is in the 0.1.11
changelog): dolly-build add now also counts the device modules a recipe declares itself (since the
terminal left Pi's packages, a recipe that declares display@0 itself and installs no package that
does lost the terminal's package; the interview's build stopped at "declares display@0"), the
regression in npm-browser's upgrade case, and the interview's terminal package and its 13 pins at
round 21's recipes (fix/npm-display 624a1a10c, merged b20bd48eb). Not 0.1.11 blockers: the native
Donna Linux zip (not a release deliverable: the release ships the seeds, npm and the site; Codex's
tested include-terminal.patch goes into Donna after the verdict) and Donna's conformance findings
(Codex's, tests only). npm-browser changed, so it runs 10 times alone before the round: round21c
(godot-gpu run 1 had passed) stopped for unit round21d: godot-gpu 10x, npm-browser once with the old
dolly-build (its new check should fail it), npm-browser 10x, then the round and its verdict;
rc0111-chain8 after it. Candidate about 13:30.

08:05: Codex: a fresh checkout cannot stage zig-llvm's Emscripten headers (nothing provisions
.cache/emscripten since build.sh dropped emsdk). Not a 0.1.11 gate: every release publishes the
input (byte-identical, dist/static); fix in the next core round (tasks/20261221-081849-zig-emscripten-headers-fresh-checkout).

08:36: round21d: godot-gpu 10 of 10 (each Chromium then Firefox); npm-browser with the old
dolly-build fails on its new check ("add installs the terminal for the display@0 the recipe
declares"), so the regression catches the bug; npm-browser 10x with the fix now.

10:20: round 21d's suites failed test/custom-session-browser.mjs (Chromium): a session's restore
read the terminal's three packs, which the display Worker side reads at every boot (Codex's no-store
probe), where the test asked for no pack at all; the first such miss in 12 runs, the store's cause
unmeasured (tasks/*-terminal-packs-store-miss, 0.1.12). Fix, test only: a restore may read the
terminal's packs, which its metadata names, and no other pack or snapshot (fix/custom-session-
terminal 5b7963cae). Unit round21e: when 21d's suites end it stops 21d (no verdict possible), merges
the fix, custom-session 10x alone, then the round and its verdict; rc0111-chain9 after it.

10:49: custom-session-browser 10 of 10 alone with its fix; round 21e on 1dc5e597f started 10:48
(seed to gpu, images reused); rc0111-chain9 packages and serves the candidate after its verdict.

12:33: round 21 PASSED on 1dc5e597f (round 21e: seed, images, compiler, lint, suites 11:36,
gpu 12:32, 55 min, 0 failed). round/21 merged into main (d60369363); fix/webkit-memory,
fix/godot-quit, fix/npm-display and fix/custom-session-terminal are in main. rc0111-chain9 now
packages (domain list), runs release-checklist.sh and serves 9045 and 4873.

12:45: rc0111-chain9 packaged the candidate (release dc90e5d0, domain list), then
release-checklist.sh ended in step 2 with no message: a PEM header with no body between its lines
(Ladybird's or mbedtls's parser string table) made the body's grep -v exit 1, which set -euo
pipefail turned into an exit. Fixed on main: 73d8a3c6b, then 940f24610 (sed in place of grep, so
a grep error is not hidden either; Codex's review, three controls). The round's tree keeps its
commit (a commit there voids the verdict): rc0111-chain10 runs main's checklist at 940f24610
(sha256 ec2307846b96816d...), a copy whose project_dir is the round's tree, against 1dc5e597f
and the same releases, then serves 9045 and 4873. The tag's commit holds the old checklist; the
release ships no checklist (it is not in npm or the site).

13:00: Pages' 20,000 files (Codex's count, checked): published v0.1.8 5,710, v0.1.9 6,250, v0.1.10
6,560 files (each with its deployment.sha256), 18,520; v0.1.6 and v0.1.7 already in
work/rc019/retired. 0.1.11 adds 5,756 sealed paths, 4 manifest and header paths, 206 pack parts
and up to 395 other parts: 5,966 to 6,361 files, past the limit with v0.1.8. The checklist's
documented step, if it stops there: v0.1.8 moves whole to work/rc019/retired (fingerprint before:
5,710 files, 24,498,940,237 bytes, deployment.sha256 7d176f10aaf60f01, listing d725626dd94669c7;
work/night-2026-12-09/v0.1.8-fingerprint.txt), and the release notes say that 0.1.8 leaves the
site. Then v0.1.9, v0.1.10 and v0.1.11 with 4 root paths: 18,780 to 19,175 files, so the later
showcase (videos, agents/ pages) has 825 to 1,220 files left; past that, v0.1.9 leaves too. The
deployment's actual count follows from step 6.

12:57: step 6 stopped at Pages' limit as expected: v0.1.11 has 6,341 files (export-cloudflare-pages:
"exceeded by 4865: v0.1.8 5710, v0.1.9 6250, v0.1.10 6560, v0.1.11 6341"). v0.1.8 moved whole to
work/rc019/retired (fingerprint after equals before: 5,710 files, 24,498,940,237 bytes,
deployment.sha256 7d176f10aaf60f01, listing d725626dd94669c7). The deployment: v0.1.9, v0.1.10,
v0.1.11 and 4 root paths, 19,155 files; 845 left for the showcase. Release notes (the owner's):
0.1.8 leaves the site. rc0111-chain10 reruns the checklist, then serves.

13:09: THE CANDIDATE IS SERVED. release-checklist.sh (main's at 940f24610, against 1dc5e597f)
passed every step: sealed site v0.1.11 accepted (release dc90e5d0), npm packages packed, installed
into an empty app and booted, the deployment (v0.1.9, v0.1.10, v0.1.11: 19,155 files) assembled
and every version booted from it as Pages serves it. v0.1.11's deployed list: 537ddc1b8a87c6e1
(for NOTES.md). Served: http://127.0.0.1:9045/v0.1.11/ (dolly-serve-rc0111), npm on 4873
(dolly-npm-rc0111, dolly-build latest 0.1.11), https://192.168.1.157:9443/v0.1.11/ for the
owner's iPhone (dolly-lan-https: COOP and COEP kept; CA on http://192.168.1.157:9444). The
owner's steps 4 to 8 (tag 1dc5e597f, push, gh release with the seeds, publish-npm, wrangler
deploy, boots, archive) are in work/night-2026-12-09/rc0111-chain10.log; nothing was tagged,
pushed, published or deployed. Release notes: 0.1.8 leaves the site.

13:28: Donna's Linux zips (not a release deliverable; for the owner to try): Codex's
include-terminal.patch on Donna's fix/display-terminal (29a1aca; its comment kept as before:
packages come from the published site). Built against round 21's images, both zips boot all three
of their images from the zip alone, fresh home, no network (Codex's probe.py --smoke): X11
(158,047,230 bytes) and Wayland (158,069,691 bytes), default, desktop and wine each READY. In
work/donna-terminal/target/release-zip/. Donna's main still lacks fix/display-terminal (the runtime
Dolly pins, b7c618112, is on it).

18:37: the owner: "home planner goes with the release for sure". Its code, image (home-planner) and
tests were in round 21, but the domain list did not name it, so the candidate's site lacked it
(only pi-pane). Checked: no private data in its recipe (the layout stays private), 46 packs
(266 MB), about 50 to 60 files of the deployment's 845 left; no home-planner branch holds work
outside the release commit. round/21 = 4a309de73 (the list names home-planner). A commit voids the
verdict, so unit round21f runs round 21 again from seed (images reused, about 1 h 45), and
rc0111-chain11 packages (checking the release has the home planner), runs the checklist
(main's 940f24610 copy) and serves the new candidate. The owner opened ufw 9443 and 9444 (18:35);
the candidate served until then has the same iPhone fix.

20:23: round 21 PASSED on 4a309de73 (round 21f: suites 19:26, gpu 20:22, 0 failed), the commit
whose domain list names the home planner; merged into main. rc0111-chain11 packages, checks and
serves it. The owner's tag is now 4a309de73.

20:43: THE CANDIDATE WITH THE HOME PLANNER IS SERVED. rc0111-chain11: packaged (release 92633c38),
release-checklist.sh (main's at 940f24610) passed every step against 4a309de73; deployment v0.1.9,
v0.1.10, v0.1.11 with 4 root paths, 19,193 files (the home planner added 38; 807 left for the
showcase). v0.1.11's deployed list for NOTES.md: d72d6b46989f2251. /v0.1.11/home-planner/ answers
over the LAN (https://192.168.1.157:9443). The owner's steps 4 to 8 are in
work/night-2026-12-09/rc0111-chain11.log (tag 4a309de73); release notes: 0.1.8 leaves the site.

21:41: the owner, of cher's phone shell: "OF COURSE I WANT CHER IN THE RELEASE THATS LIKE THE MAIN
THING." cher-phone (phone-shell, its launcher, the same programs as apps; built and tested in round
21, 17 packs, 30 MiB) was not in the domain list; round/21 = 7d4f98653 adds it beside cher-session.
Unit round21g runs round 21 again from seed (images reused), and rc0111-chain12 packages (checking
the release has the home planner and cher-phone), runs the checklist and serves. Candidate about
00:30; the owner's tag becomes 7d4f98653. The LAN proxy: Safari opened the typed address as
http://, which the HTTPS port refused; port 9443 now takes both (work/lan-https/proxy.mjs). The
owner's iPhone reaches the candidate (Chrome on iOS).

22:45: the owner (through Codex): one more round before releasing, with every fix that makes 0.1.11
as stable as possible. Batch fix/stability (work/stability, from 7d4f98653): poll read once
(f071f055a, Codex's poll-once with test/poll-packet.test.mjs), touch@0's lease stack over cher (in
progress), Ladybird/whitney/ImGui image retention (Codex's patch under
/home/daug/dev/auto/codex/audit/resize/), and the checks of Codex's ranked notes
(/home/daug/dev/auto/codex/audit/release-stability.md: queued input after an unexpected cher exit,
recovery of a previous save). The landing (the new front page, the old demo list linked) joins it
if verified by about 06:00. 21g's candidate stays intact as the fallback. Then one core round from
seed, every image rebuilt from the new seeds, exact final revision, every test occurrence counted.

22:23: fix/stability (work/stability, from 7d4f98653), each change reviewed by Codex:
- f071f055a poll: each descriptor read once (test/poll-packet.test.mjs; the old handler fails it).
- 1210d1c78, 8bdd3529e, fbc355d58 touch@0: a lease stack (a program over cher reads the fingers;
  the holder resumes with a cancel of each finger it had down), a finger's move, lift or cancel only
  after its down, /dev/touch readable only with a record to read (touch-browser.mjs's nested steps,
  touch.c nest and nest quiet).
- d2c28c67f, 04bd4ccb9 cher: drain-input before the recovery shell of cher-session and cher-phone
  (Enter alone, the shell only if it succeeded; demos/cher/test/drain-input-browser.mjs).
- 3fd483539 whitney: images resized and released; Ladybird and ImGui keep one each (Codex's patch,
  c-window.c checks it).
Next, after 21g ends: the fallback set aside, a kernel and the changed images built, their tests 10x.

22:30: Codex's native review of the batch, no remaining blocker: fbc355d58 clean under ASan/UBSan
with the actual module (the three stale cases poll 0; 528 cycles, 2,640 synthetic cancels for 0 to
10 fingers, batches 1 to 12, release and exit, quiet and not; four deep, a covered pid removed,
labels, EOF/HUP, wrap, 512 stale records, EPROTO); 04bd4ccb9 on a real Linux PTY waits for an empty
Enter after 510 characters and two late marker lines, fails on EOF and on a non-tty (d2c28c67f
returned 0 on all); 3fd483539's six files equal Codex's tested patch. Still owed: the Wasm builds and
the browser and GPU runs, after 21g.

23:25: round 21 PASSED on 7d4f98653 (round 21g: suites 22:30, gpu 23:25, 0 failed), the domain list
with the home planner and cher-phone; merged into main. rc0111-chain12 packages, checks and serves
it: this candidate is the fallback for the final stability round (fix/stability).

23:46: the 21g candidate (7d4f98653, the home planner and cher-phone) passed release-checklist.sh
(main's 940f24610 copy): release 5347c0ee, deployment 19,212 files (Codex's projection; 788 left for
the showcase), deployed list 428d57f2b02a675d; served on 9045 and 4873 and the LAN. It is the
fallback: its publish files go to work/rc0111/fallback-21g (stability-verify), and its tag would be
7d4f98653 with the steps in work/night-2026-12-09/rc0111-chain12.log.

00:03 (22 Dec): the batch on the new kernel passed its first run (poll-packet, touch, drain-input,
c-window, core); the 10x loop runs. Codex: 365 of the 370 catalog snapshots still bore the old
runtime build ID, and inspectSnapshot compared only the image build ID, so the round would have
reused old-kernel builds (system-build, core, kernel and ps among them). The owner (to Codex): "When
the kernel changes all images should rebuild, theres no way around that in my opinion." Fixed at the
cause: ae05d6f53 (fix/stability) makes a kernel change rebuild every image (docs/development.md
says so). stability-verify3 (work/night-2026-12-09): the kernel's other users once, the pins
committed, ae05d6f53 merged, then round.sh seed..compiler rebuilding all 370 at DOLLY_IMAGE_JOBS=4
nice 10 (about 6.5 h on a quiet machine; a guard stops it under 6 GB free: the rebuild breaks about
21 GB of links other trees hold) and a check that every catalog snapshot carries the new runtime
build ID. The landing joins after 06:00 if verified; the round's suites and gpu then run quiet.

00:30: the batch on the new kernel (round/21 at db64beb1a with the five rebuilt images): poll-packet,
touch-browser, drain-input-browser, c-window-browser and core-browser once, then the first four 10
times each alone: 45 of 45 passed (work/night-2026-12-09/stability-verify2.log). Next,
stability-verify3: process, process-memory, pty, terminal, input-keys and image-input once, then the
full rebuild.

00:40: Codex's browser resize probe on :155 (private copy of db64beb1a with the 62 pins, the 23:53
ladybird-whitney, kernel 6a203e98 / runtime b1669676, Chromium on the NVIDIA adapter): 260
resize pairs of Ladybird on whitney on cher (960x640 and 1280x800), 520 red and blue frames
confirmed, a key, Ctrl+W and the guest's exit 0, 327.6 s; gpu.stats.allocatedBytes 20.3 to 30.1
MB from pair 12 on, against 471 MiB of growth over 80 pairs before 3fd483539. Probe:
~/dev/auto/codex/audit/resize/browser.md; log ~/dev/auto/codex/runs/overnight/gpu155d.log.

Two iPhone findings tonight (the landing's streams), both in the release's images:
- cher traps when the canvas is over 2304 device pixels tall (DOLLY_DISPLAY_MAX_HEIGHT): a
  393x852 iPhone at scale 3, any iPad in portrait. input@0's resize carries the canvas uncapped;
  tina's Display.frame ignores the kernel's EINVAL for a size over the maximum and cher draws past
  its frame. Stream B fixes it in tina (the screen fitted uniformly), a commit of its own for this
  release.
- WebKit with the iPhone's 16 GiB room for shared memories: 12 of 19 landing runs failed (boot
  "invalid state", installs "I/O error" thrown in packages@0's TransformStream chain); the owner's
  "the apps don't work". Stream C on fix/ios-install, report 04:30.

00:41: Codex, packages@0 (independent of the iPhone failure): host/packages/transport.mjs:114
publishes the successful EOF when sent === size, before page/packaged-snapshot.mjs:402 checks the
snapshot's size and hash on the iterator's next next(); the kernel has renamed the file by then
(kernel.c:138-151), so a pack failing the image's hash installs as a success. Reproduced with the
real transport (7 B, 1 MiB, 1 MiB+5; ~/dev/auto/codex/runs/overnight/finish-package.mjs). Page-only
fix (hold the last piece, publish the EOF only after the iterator is done), with a regression test:
stream C, its own commit on fix/ios-install, cherry-picked into the release.

00:46: the packages@0 EOF fix: stream C's 0e54bb7a5 (fix/ios-install), reviewed by Codex against
f59de2e31 (its three tests fail on the old transport and pass on the new; seven more checks with
the real transport: 2 MiB+3 split for the mailbox, a cancel while awaiting the final reply, later
installs, a blank error, four fragments; every Worker ended, COMPLETED advanced, the final bytes
only after success). Cherry-picked onto fix/stability as 6e5a75d89 (test/packages-transport.test.mjs
3/3). It joins the morning round with the landing; the browser install tests run in its suites.

01:08: cher's crash above the display's largest screen: stream B's 5c2b74b1d (feature/landing-cher),
cherry-picked onto fix/stability as a0f3118a5. tina's leases.mojo fits the page's canvas into
4096x2304 by one factor (width, height, scale), Input.read applies it, cher, phone-shell and solo
read through it, and Display.frame gives no frame of a size the display refused (native check in
demos/tina/test/bindings.mojo). The landing at 393x852@3 and 1000x2600@1 in Chrome and Firefox:
frames 1062x2304 and 886x2304, frames keep coming; unfixed, 393x852@3 fails. tina's sources
rebuild cher-build, mojo-terminal, whitney, enya, adele and their dependents: the morning round.
Codex reviews it. Stream B's title bar and swipe (0d8849d91, windows-browser 10/10 in both
browsers) go to feature/landing through stream A.

01:19: Codex reviewed a0f3118a5 (cher's fit), no blocker: tina's both versions linked against the
unchanged host/display/client.c with a simulated reply (old: 640x480 writable pixels for 1179x2556;
new: none and no begin_frame, then 1062x2304, refusals of 4097x800, busy, wrong sizes and a failed
set_size, then 886x2304 and 640x480); input and touch map through host/modules.mjs framePoint, so
fitting only RESIZE is right; 1350 triples (594 scaled) and 486 browser against Donna coordinate
checks passed. The five Mojo archives reach 12 images. Keep all three leases.input.read callers in
the morning merge. An older issue (rotation under a nested input lease) filed for 0.1.12:
tasks/20261221-161915-nested-lease-rotate.

01:32: the iPhone's install failure (the owner's "the apps don't work"): stream C's 5ab2512b2
(fix/ios-install), cherry-picked onto fix/stability as 5cc136143. DecompressionStream gives each
fed piece's output as one buffer: fed 16 KiB, a 27 MB pack came out as about 1,700 buffers of 50
to 600 KB, and under iOS's 16 GiB room a WebKit Worker holds only 16 to 128 MiB of buffers under
512 KiB, so installs ended in "Out of memory" (amy: I/O error). Fed 1 MiB, every output is 2.5 to
5 MB. WebKit as an iPhone (the landing's test): 15 of 20 installs failed before, 7 of 7 runs that
booted passed after; Chrome and Firefox pass. Codex: pi-dolly, git, default, python, cc and ps
reconstructed with both decoders against 21g, exact bytes and hashes, a damaged pack and a wrong
final hash rejected. Still open: 3 of 10 runs did not boot in the cage (stream C, 04:30).

02:01: the landing (feature/landing 99e70de06, work/landing clean), stream A's final report: streams
C (scroll: f4db07057, 14f61083b, the spring fix c8383b801) and B (title bar and swipe: 5f287e914)
merged; pins 2f04601b0; dolly-docs for href 5571b6dd6. 10x alone in both browsers, all passed:
landing-browser (desktop and phone), landing-gpu-browser's desktop case (:148), front-browser. Once
after each merge, passing: scroll-browser, windows-browser, test:source 493/493, site-release,
browser-apis, host-modules. Not run: landing-gpu-browser's phone case (GridCraft's Back needs the
Craft rebuild): 10x before the morning round. 39 of 42 tiles measured, all open on PC and phone
(Xonotic, 0 A.D., Lean not fetched); first frame 0.8 s Chrome, 2.0 s Firefox at load 19 to 38 (0.4
and 0.9 s at load 5). Leftovers: tasks/*-landing-followups, *-key-bar-relayout.

02:06: the iPhone's root cause, stream C's 9845ff818 and f1326e712 (fix/ios-install), reviewed and
approved by Codex, cherry-picked onto fix/stability as e83c5cd35 and 07e818911. runtime@0's
room.mjs filled WebKit's room for shared memories on every scarce boot to measure it for
/proc/memory, and afterwards the page could hold only tens of MiB of small ArrayBuffers (43, 204,
187 MiB in three caged boots, against 828 to 3,932 MiB without it). Removed; /proc/memory's ROOM is
now zero, "unspecified", on every browser (a failed 16 GiB reservation identifies neither a total
nor iOS); RESERVED stays; no kernel change (process-kernel.c only prints it). The cage
(test/browser.mjs) measures on a page of its own and is worded as a scarce-memory stress test.
Proof with the four fixes (the EOF fix, the 1 MiB feeds and these two), WebKit caged, load 28 to
33: 10 of 10 landing boots, 6 of 6 landing-browser runs (12 Python installs, desktop and phone
pages), every run scarce (kernel 4 GiB, limit 512 MiB observed); memory-browser passes in Chrome,
Firefox and WebKit. Before: 15 of 20 installs and 3 of 10 boots failed. Not tried on a real iPhone.
fix/stability now: the stability batch, ae05d6f53 (kernel change rebuilds every image), the
packages@0 EOF fix, cher's fit, the 1 MiB feeds, room.mjs removed and ROOM zero. test:source runs
on the merged tree before the morning round (work/stability has no dist).

02:09: all three landing streams finished (A's final report recorded above; B: cher's fit and the
title bar and swipe, cher-browser 10/10 in Chromium; C: the scroll, the iPhone's install and boot
fixes). Queued for the morning, unit final-round (work/night-2026-12-09/final-round.sh), after
stability-verify3 passes:
1. Merge fix/stability (the EOF fix, cher's fit, the 1 MiB feeds, room.mjs removed, ROOM zero) and
   feature/landing (99e70de06) into round/21. A dry run in a scratch worktree: fix/stability merges
   cleanly; feature/landing conflicts in 11 recipes, every hunk pinned digests only (kept
   round/21's; the seed stage pins again); a hunk beyond digests aborts the merge.
2. round.sh seed..compiler (the landing's, tina's and the merged recipes' images; JOBS=5).
3. The tests not yet run 10x: test:source once (work/stability has no dist), cher-browser in
   Firefox 10x (:149), landing-gpu-browser 10x with its phone case (:148, after the Craft rebuild).
4. round.sh lint..gpu, then the verdict. The candidate chain after it, by hand.

02:15: Codex reviewed final-round.sh (with its handoff checks: stability-verify3's own log lines,
the seed-images-compiler chain at HEAD, the reviewed commits 07e818911 and 99e70de06 merged by
commit), no blocker: the handoff block in a private repo passed its success and moved-branch cases
and stopped on all 12 negative controls; both merges replayed from f59de2e31 with the resolver (11
conflicts, 372 recipes with landing and landing-home; the merged cher archive 0a60009786b470fa, 37
files with drain-input and leases.mojo); the six affected source archives rebuilt and pinned twice,
identical (26 recipes, 35 pins); 1,292 artifact rows and 190 sources match their pins.

02:41: Codex, the EOF fix (6e5a75d89) in real browsers: the default page's amy on a private
loopback with 21g's assets, the dolly-docs, jq and ripgrep packs unmodified and only their merged-
image metadata made inconsistent. Chrome 156.0.8078.47 and Firefox 155.0 installed all three on
21g; with 6e5a75d89's transport.mjs (and again with 07e818911's packaged-snapshot.mjs too) both
refused all three with EIO, no checked file, the installed list unchanged, and installed them again
on the same page with good metadata (the same package rows and file hashes as Donna).

03:59: Codex, rehearsing the final merge: demos/personas/interview/Dollyfile-interview (below
demos/DEMO, never pinned by the round) goes stale once the merges change dolly-docs and pi-dolly,
and dolly-build would reject it in the npm set. final-round now pins it from the tree after the
build stages (refresh-interview-pins.mjs), commits that, runs the build stages again (images
reused) and checks the pins at HEAD. After packaging: build the interview through npm against the
candidate's registry. The durable fix: tasks/20261221-185936-nested-recipe-pins (0.1.12).

07:19: stability-verify3 PASSED: every one of the catalog's 370 images built again on the new kernel
(runtime b1669676; images in 397 min, 00:41 to 07:18), the compiler stage in 0 min with the seeds
unchanged (the kernel's fixed point), no pin commit in either stage (HEAD stayed f59de2e31), and the
final check found 370 catalog images, the recipes' list, none built on another runtime. The
relinkers gave back 212 snapshots and the rewritten packs (disk 25 GB at the end). final-round then
passed its handoff checks and merged 19a9bf128 (fix/stability, 12154ce33) and 99e70de06
(feature/landing, 6fc5f7762; 11 recipes with digest-only conflicts kept round/21's digests), and
runs round.sh seed..compiler on 6fc5f7762.

09:36 (22 Dec): final-round's 10x runs all passed (amy, cher in Firefox, landing-gpu on desktop and phone).
Its suites: 172 passed, one failure, perimeter-browser: the test boots every module, and href@0 (new
with the landing) needs a page that lists links. Fixed in 5f637e8d8 (fix/perimeter-href; the
hostile guest now attacks href@0 too; 10 of 10 in both browsers). Restarted from seed on it, images
reused: units final-round2 and final-chain2. https://rc.local:9443 serves the 21g candidate until then.

12:05 (22 Dec): READY TO PUBLISH. The final round passed on ca6ac9516 (suites 173 passed, gpu 50 passed)
and is in main. The candidate, release d633db86, has the landing as its front page: packaging added
the domain's pages only in the later showcase step, which would then have been refused; fixed on main
(41f76b4ad), the same commit packaged again. The checklist's steps passed on it; its last, every
version booting from the deployment, first counted the landing's late request against v0.1.10, a race
in the checker (fixed, a60b5c15c), and passes in Chrome and Firefox. 19,377 files. The interview,
built from the candidate's npm packages, passes in both. Served at https://rc.local:9443.
The owner publishes: work/rc0111/publish.sh (git, npm, site, check, archive); notes in
work/rc0111/NOTES.md. Not tried on a real iPhone yet.

Codex, 22 December: on the candidate d633db86, a saved session with a Git repository restores offline in
Chrome and Firefox, twice each, the server shut and the browser started again.

Before the round with the Pi apps and the workspace (22 December), the coordinator's own list:
- Licence texts: settled, no package changes. Every .mojo file of mojo-max.tar.gz (103) names Apache-2.0 with LLVM's
  exception, which frees compiled-in code from carrying the text; docs/licences.md said max/ had another licence
  and is corrected on round/22, Padu's row added.
- Padu's source offer: packaging must carry padu.tar.gz and deps-00 to deps-02 beside the package, on the site
  and in the npm package. Check it in the packaged files, not in the lists.
- Padu carries 14 providers' logos and GitHub's, unchanged from upstream (notes-P.md names the files). For the
  owner to know before publishing.
- The lists of notes-P.md, notes-G and notes-W.md, amy's category line `padu | Padu` under Agents among them.
- After the seal and again after the Pages files, Codex's check (read-only, seconds; its copy and notes are in
  work/rc0111): `node work/rc0111/seal-check.mjs ROUND work/rc0111/releases/current ROUND/build/pages-v0.1.11/v0.1.11`,
  ROUND the round's checkout. It must exit 0 with `PASS pages`, the round's commit and the seal's digest. It
  passes on the candidate of ca6ac9516 (seal d633db86). It adds to the checklist and replaces none of it.
- round/22 (work/stability, 22 December 16:56): main with tests/lean, feature/workspace, fix/gpu-note and
  feature/padu merged without a conflict, the site's and npm's lists, cher's programs and the landing's first
  screen with Pi GPUI and Padu. Later commits of the agents' branches are merged again before the round.
- 16:57: the candidate that is ready as it is (ca6ac9516, seal d633db86) moved whole to work/rc0111/checkout, a checkout
  of its commit with build/pages-v0.1.11, build/npm-v0.1.11 and the four seeds; publish.sh works there and the
  npm server (4873) serves from there. work/night-1201 is free for round/22.

22 December, 20:16: the owner, trying the local demo (http://127.0.0.1:9047/): "Regarding the urls, what are you planning?
Also I don't see the home planner anywhere". The front page linked neither the home planner nor the workspace; only the menu
at images/ did. Fixed on fix/front-page-apps (tiles under More, links in the page's line; packaging only, no image changes),
its test passed once in each browser. Round 22 runs on without it; it is merged after, and the round runs again on its images.

20:20: the owner, of the demo with the home planner and the workspace on the front page and of the URL plan: "Ok I like this
lets release. Whats the timeline?" Round 22's GPU stage has one failure, desktop-airtime in Firefox: one immediate look at the
focus after the click that took the pointer. A bounded wait is on fix/front-page-apps, being run ten times in each browser.
Then the round again with both, the candidate, and the owner's publishing.

20:32: the owner: "Ok. I want you as the main agent to focus on the release. You have full authority to tag and push. I got a new
yubikey registered on this PC that should work for npm so the extra hassle shouldn't be necessary. I updated the token in
~/.cloudflare." So the main agent does the release's steps for 0.1.11 once a round has passed: tag, push, GitHub release, site;
npm with the owner's touch of the key.

20:37: the owner on the push, whose unpushed commits hold the dropped 3D New Era AI port in 29 of them: "Option B, thats fine" (push as is).

## The release check's key list (22 December, 21:55)

The checklist stopped on `dolly-padu-deps`: Padu's and Pi GPUI's vendored crates carry twelve sample private keys that
`config/public-test-keys.txt` did not list. Each was compared, by the SHA-256 of its PEM block, with the crate downloaded from
static.crates.io: twelve of twelve are upstream's published test keys. They are listed on main; 0.1.11's tag (68ab04e81, the commit the
round passed on) has the older list, so its checklist was run from a copy that reads main's list, with nothing else changed.
What let it through: no test compares the list with the images before a release's last step. To do in 0.1.12: the artifacts suite does.

## Released (22 December)

- Round 23 passed on 68ab04e81 (21:42); packaged as e720e161; checklist passed 22:12 with v0.1.9 off the site too (Pages' 20,000 files;
  kept in work/rc019/retired). The npm packages booted in Chrome and Firefox, and the company workspace built from them passed in both.
- 22:15: tag v0.1.11, main and the GitHub release with its four seeds (their digests are the pins); the videos' release is public.
- Site: uploading from 22:15. npm: waits for the owner's key (tmux window 7).
- The owner, 22 December about 22:40: "hold off on the demo video upload step, I want to create a bunch of videos after the deploy".
  No new video goes to the site or GitHub until the owner has made and picked them; then the showcase deployment (docs/development.md).
- npm, 23:49: all 124 packages at 0.1.11, each one's `dist.integrity` equal to the tested tarball. evince and wordcraft
  stood at npm's placeholder `0.0.0-stage` for ten minutes or so after their publish.
- Site, 22:59: slopshare.dev and daugasauron.com lead to /v0.1.11/; v0.1.10 and v0.1.11 boot on both in Chromium and
  Firefox. The comparison of every file was stopped at the owner's word (20261222-235823-site-check-downloads-everything).
