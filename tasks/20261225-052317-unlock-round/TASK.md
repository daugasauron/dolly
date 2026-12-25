# The unlock round: as close to native as the browser allows, then the good demos moved onto it

- STATUS: OPEN
- PRIORITY: 400
- TAGS: core,gpu,performance,unlock

## The owner's words, 25 December 2026

"I like this. Go ahead. There must be other stuff as well? I want to unlock the maximum amount of hardware to be as close to native as possible."
"Ok, organize the round that unlocks optimizations such that the next round can have better performance. Complete the high importance tasks in this round
as well but don't make it take too long, I want to have shorter iterations going forward. Keep the swarm running, and use 5 agents for the round upgrade.
One things are upgraded, migrate the good demos to it."

This answered the proposal of the same morning, so it also decides:
- programs see the host's true processor count, everywhere, with no fixed four (20261224-020031-processors), with a mended `sched_yield`. The owner, 05:26:
  "Btw yes the sstem should be able to see how many processors the host has not hardcode to 4." So the exception for small devices is dropped too;
- order: the graphics module (page side), Mojo's printer, one core round;
- the ban on mending the system from the swarm is lifted for this round's five agents, and for them alone.

## The demos, in the owner's words

| Demo | What was said |
| --- | --- |
| A world made of twenty lines of C | "I wnat to make this look more detailed and get some focus" |
| A house of windows over the sea | "this is great, but the controls are weird, I want a complete OS like environment from this one, that can launch other programs as well (through amy?). Be more creative" |
| A city built from the code that holds it up | "absolutely great I love it" |
| Six worlds to walk through | "it's good but I want you to push the details of the graphics a lot more" |
| Every line Dolly ever had | "I like the concept but presentation is bad" |
| Every byte of this computer | "this one is great !!" |
| Git being compiled, as a city | "this is cool" |
| new: an office | "you're in an office, and you can break anything, and choose different tools to do so" |
| new: dominoes | "one that's like elaborate dominoes" |

"Also push the limits more and be more creative..."

## The shape of the round (coordinator, 25 December, from R4's measurements of rounds' logs)

- A whole catalog takes 6.3 to 6.8 hours because of its 370 images, not because of waiting. The images under the good demos are 109; without Ladybird 76.
- Wave 1: those 76, the core's suites and the graphics tests; calculated 1.85 hours with the processors to itself. Then the demos start to move.
- Wave 2: Ladybird and what stands on it, on the same commit; the house of windows moves after it. The rest of the catalog when it is needed.
- The kernel's seed is pinned before the images (about 2 minutes), so nothing is built twice. The C compiler stays, unless the core's changes need a new one.

## State of the round (R4, 25 December, 06:15, branch round/unlock)

- In: round/core with round/gpu (449005a20), round/fewer, the round's scripts, C, Rust and Go seeds restamped (the process contract only adds). All 512 source tests pass. Nothing of round/core has run in a browser yet.
- Waiting: round/mojo (the printer), round/speed (OpenBLAS with locks, NumPy on it, SciPy; SIMD per package), round/amy-gui (built by the core's zig; its build and window test are queued).
- The order: the 97 images of `config/round-images.txt` that do not stand on the Mojo compiler, then round/mojo, then the twelve that do. Calculated 1.85 hours if round/mojo is in from the start, 2.2 if it comes between.

## cher and what stands on it (R4, 25 December, 18:16, from round/unlock b52b453c7)

- One run each in Chrome and Firefox on the round's images, load 40 to 84: sdl-cher, cher-touch, terminal-touch, cher,
  early-keys, whitney, x-dialog, terminal, phone-shell, landing, landing's windows, dolly-window green; enya in Chrome.
  The first seven ran on cher as built at 17:36 (the resting finger, solo's early keys), whitney's again on whitney as
  built at 18:12, the others on the build before it.
- sdl-cher had been red in both: with a second workspace cher held a resting finger back until it moved. Mended in
  462746f33. cher-touch was red once at a wrong line of its new step (d3c728a34, the test only).
- The coordinator's play on an emulated phone, 390x844: nothing red; Ladybird's part waits for its image.
- With Ladybird (its test green in both browsers, 18:44): cher-gpu on the card in Chrome twice and in Firefox 25 of 29. One
  Firefox run was black, very likely the page reading the older of two reports of the canvas (mended in 408facf9a: forced, it
  gives that picture in both browsers). Three at one moment never got past loading, at load 65 to 71 with the profile on the
  disk: `work/swarm/needs/r4-firefox-session-never-past-loading.md`. After the mend cher-gpu and gpu-render are green once
  in each browser (19:39 to 19:42), Firefox's profile in memory.

## The last steps before anything is packaged (R4, 25 December)

An image of this round keeps only its packs: its snapshot goes once the packs, unpacked, give its digest (7b1da7a54; the
tree's `build/standing-packs.json` records each, never committed or packaged). A plan then checks such packs by name and
size only, so before the site or an npm package is made, and after the last build:

1. Every pack is hashed in full against its name, recorded or not, and its sizes against every image that names it:
   `work/swarm/scratch-R4/hash-packs.mjs round/dist`, "0 wrong". Measured on 206 images: 1280 packs, 1.23 GB, 15 s with
   the PC busy; about 2 minutes for a catalog of 8 to 9 GB.
2. Every image, merged from its packs, gives the size and digest its metadata names: `snapshot.mjs check round/dist` with
   all of the catalog's images, exit 0. The 31 images dropped on 25 December, 4.8 GB, took under 2 minutes in one process.
3. The key search has read every image's bytes. release-checklist.sh as it stands passes over an image without a snapshot
   and says nothing, so its green counts only with R3's `next/read-packs` in, which reads the packs instead.

## Done when

The round has passed on its branch, the measurements of `/hardware` before and after stand here, and the demos above run on the new images.

## State (26 December 2026, 04:20): the last page state, `round/last-page`
- **WebKit, a start that stands still.** Two different faults, in Playwright's WebKit on this PC, not measured in Safari:
  1. The page itself is silent. `releaseLock()` on a stream reader holds a lock while a collection waits for itself (mended in
     WebKit on 4 November 2026). 716d0358f no longer calls it. The front page's loop (25 rounds of 4 cards) had 5 stops without the
     mend: 4 of this kind by their stacks, one not shown. With the mend it had none of this kind. World's start alone:
     29 ready and 2 stood without it, 32 of 32 ready with it.
  2. **Open:** a start waits for an answer that never comes. Seen 4 times in 375 openings before the mend, and in 2 of 25 rounds
     with it (both world, at 123 of 126 MiB). Which answer is missing is not known. Loading the page again helps.
  The front page's test was red once in WebKit (03:19, machine after dominoes stood still, 180 s). It stays a red, with fault 1
  as its likely reason: that run's stack was not taken.
- **The GPU note took a program's click.** Its x, new since 4bb7cdff9 (25 December), lay over adele's cancel button for ten seconds
  after each program that opens a GPU where there is none. Found by adele's red in the pass. The note now takes no press (b47952040).
- **dolly-window's test** pressed paste without waiting for the copy. With the copy two seconds late it fails with the pass's message
  (mend fffa18dd6, in: green whole in Firefox 05:36). Its last step, the held pointer, was red in Firefox under load: the cause is open.
  Since b1874dd5d the step says which half was missed. It is not quite the same check: the crosshair must be the last of the captured
  and crosshair lines, so another shape after it would pass (R3). Ten runs alone in Firefox are due.

## State (26 December 2026, 06:00): round/unlock c279beb5e has the one page state
- Source tests 548 of 548 on it. The front page's test whole in Chrome (32.1 s), Firefox (43.4 s) and WebKit (66.9 s), 376 images, none
  stale; Pi GPUI's in both; world's in both, its phone run, its sizes at 1600x900 and 360x740; cyndi's and its console's in both (04).
- Codex was built in 57 minutes with codex-agent: 18.7 GB of memory at the highest, all boxes 28.4 GB.
- Artifact test 15 was red for a reason of its own, not for the incomplete catalog: machine and shakira start with files in
  /workspace. It now allows what the image's own recipe names there. For machine, which names all of /workspace, it says nothing more.
- Known, for the next version: two Stops during cyndi's start end Python (20261226-053408).
- whitney by touch, red in the pass (Firefox, 06:08, load 47): it waited for a third new frame while the finished picture stood. Six starts
  gave 3 to 7 frames; no run with two was caught. It now waits for the picture (34e41eb70). The same wait, `drawing` in
  demos/cher/test/windows.mjs, stands in cher-browser, cher-touch, sdl-cher, dolly-window and ladybird-whitney. A red there with a whole
  picture is this fault and gets the same mend, not another run. For the next version: mend `drawing` itself.
