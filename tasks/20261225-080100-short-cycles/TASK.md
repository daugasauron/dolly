# Short cycles: what a change builds and tests again, and what it should

- STATUS: OPEN
- PRIORITY: 290
- TAGS: build,release,iteration

The owner, 25 December 2026: "feel free to redesign/refactor the whole build/release workflow. It's very slow and timeconsuming as it is right now. I want
shorter cycles." This is the proposal; only step 1 is written, and nothing of it is in the running round.

## Where the time went

From 9 to 23 December (work/night-2026-12-09/*.log, each stage's own line, counted once):

| Stage | Runs | Hours |
| --- | ---: | ---: |
| images | 26 | 39.2 |
| suites (about 43 min each) | 19, 9 of them red | 13.0 |
| gpu (about 55 min each) | 15, 6 of them red | 12.3 |

A red test makes the whole of both test stages run again, because the verdict asks for every stage on one commit.

Corrected on 25 December from the logs: the two means above are of the whole fortnight. Since the evening of 22 December the stages take 23 and 17 minutes
(0.1.12's round, work/night-1201/build/round), 214 tests with 6182 and 2453 seconds of their own on 4, 6 and 3 places; the queues are full to the end, so only
fewer seconds of tests shorten them. The release check's 14 minutes are not the old versions' boots, which take under one: the checklist prints when a step
starts, not what it took. About 9 are the npm packages packed and tested a second time, about 2 the site put together.

Where the seconds of the dearest tests go (0.1.12): padu 535 (113 of them a timer left running after its end, about 96 fixed waits), npm 394 (120 such a timer),
pi-gpui 287, the desktop's clipboard 201 (about 95 fixed waits), godot-gpu 176, hostile-kernel 175 (the check itself), cyndi 161 (28), desktop 155 (55), xonotic 151
(the engine's timers), the workspace's tour 144 (50), padu's launch 134 (90). Booting an image is 1 to 4 seconds in each.

What the builds yield is mostly what was there: on 22 December the kernel changed and 370 images were built for 26 hours; 306 came out byte for byte as
before. Of the other 64, 62 have a recipe below them that changed in the same run. Two, `ladybird-libs` and `emacs-gtk`, do not.
On 11 December 230 of 293 were the same after a change of the Dollyfile engine and the compiler (tasks/20261210-083632-rebuild-only-changed).

## Today and after

Build times are calculated from 22 December's, four builds at a time; tests are both stages as they run since 22 December, 40 minutes. "After" is steps 1 to 3.

| A change of | builds today | until tested | builds after | until tested, after |
| --- | --- | --- | --- | --- |
| the page | none | 0.7 h | none | 0.7 h; after a red test only that test |
| one demo (ClassiCube) | 1 image | 0.7 h | 1 image | minutes: its own tests |
| cher | 9 images, 2 min | 0.7 h | the same | minutes: the tests that open one of the nine |
| zlib | 319 images, 6.2 h | 6.9 h | zlib, and the images named with it | minutes, and the tests that open them |
| Python | 182 images, 4.6 h | 5.3 h | as zlib | as zlib |
| the Mojo compiler | 22 images, 28 min | 1.1 h | the compiler, 24 min, and those named | about half an hour |
| the kernel | 361 images, 6.5 h | 7.2 h | 2 images, 6 min | 0.8 h |
| libc, Slop, the engine | 361 images, 6.5 h | 7.2 h | the core's 47 images, 16 min | 0.9 h |

## The steps, the one that wins most for least first

**Steps 1 and 3 are refused.** The owner, 26 December: "YES IVE TOLD THIS MULTIPLE TIMES. ITS THE DESIGN OF THIS SYSTEM", to whether every image must be rebuilt
when the kernel changes. A new base rebuilds what stands on it. `round/kernel-alone` is not merged. What is left is step 2 and doing the round less often.

1. **The kernel makes no image stale.** No program holds it; what programs are built for is the contracts, whose digest stays compared everywhere. Written on
   round/kernel-alone. It ends the rule of 22 December ("When the kernel changes all images should rebuild"), so it waits for the owner.
2. **A test that passed is not run again while everything it read is the same.** The tests' own server knows each file it gave out. When a test passes, it
   notes those files, the test's own modules and the browser's version, each by digest. The verdict then asks for one thing: every test has a pass on exactly
   today's bytes. A red test costs its own minutes, not 40. It is no retry: a red run is printed and has no pass to stand on until its cause is mended.
   Nothing is guessed from names. Files a test reads past the server, with `readFile`, must go through one function that notes them too.
3. **An image stands until its own recipe, its sources or the contracts change.** A new zlib or libc does not make what stands on it stale: the program was
   built, tested and packed, and holds its own copy. This is how a distribution lives with its packages. The planner names the images built on an older base,
   and `npm run image -- --with-dependents zlib` builds them when the change is meant for them, as a security fix is.
   For it the pins go from the recipes into one file, `config/images.lock`: for each image its recipe, its inputs and its output by digest. Today a change of
   libc writes 357 recipes, and each merge of two branches collides in them.
4. **The whole catalog is built from one commit once for a release, at night,** as now, with the compilers' fixed point. It is then the only time, and what it
   finds is mended by the image, not by another round.

## What is lost, and what is not

- Between releases a candidate's images are of several commits. The lock file says which; the release's are of one.
- A fault that shows only when an old package meets a new base is found by the tests, not by the build. A program checks its contract's digest at its start,
  as before.
- Reproducible bytes, the pinned sources, the contracts' exact comparison and the checks at the browser's edge stay as they are.

## Looked at and left out

- **Keeping compiled objects in a cache:** a cache that lives across builds must be kept out of the sandbox and trusted, and after step 3 only the nightly
  build would profit. Its gain is not measured.
- **Ending early when the bytes are the same:** every image keeps the recipes below it, so its bytes change with each of them. Step 3 wins the same and more.
- **Both test stages at once:** about 10 minutes less, and tried before: on 9 December (b03a9529f), taken back in 98e46ab69. The suites took 52 minutes beside
  the gpu stage, and two tests that pass alone failed beside the load: desktop-games in Firefox on a display (load 15 to 22; it runs without a window in the
  suites now) and ladybird-app, whose sites of the internet were "Unable to connect" (tasks/20261209-125055-tests-audit). Open for a quiet machine: once the
  tests wait for states and not for times, run both stages beside each other three times, and keep it only if nothing fails that passes alone.

## Rules in AGENTS.md this changes

"A change that reaches the seed rebuilds every image, a round of hours. That is by design" becomes: it rebuilds the core's images, and every image once before a
release. "The round confirms; it does not search" stays.

## Done when

For a change of the kernel, of libc, of one demo and of the page, the time from commit to tested candidate is measured before and after, and stands here.
