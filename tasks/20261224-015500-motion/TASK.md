# motion@0: how a phone is held

- STATUS: OPEN
- PRIORITY: 40
- TAGS: core,security

## State

24 December 2026, branch `swarm/motion-0`, not merged. The owner wants it (`tasks/20261224-020040-phone-tilt` on main).
Written, with the page's question and a browser test. **Not built with its kernel and not run in a browser yet.** On no phone.

## What it is

`/dev/motion`, a file of lines: `x y z w`, the turn of the screen in the room in thousandths (`docs/host-modules.md`). `cat /dev/motion`
shows it. A module like `touch@0`, with no import, no process operation and no C library. `demos/shakira` (`swarm/wm-3d`) reads it: its
screen is a hole into the room.

## What the page gives out

- The turn alone, from the browser's `deviceorientation`: four whole numbers from -1000 to 1000, about a tenth of a degree, at
  most 60 a second, the newest one only.
- Not given: acceleration, turning rate. The heading is whatever `alpha` is: an iPhone's starts anywhere, Android's may be tied to
  where the phone stood when the page opened. `deviceorientationabsolute`, the compass, is not listened to.

## When it gives

All of these at once, else the page has no listener at all:

1. the image declares `motion@0`, or enabled it with `nena@0` on a page that has it;
2. a program of the foreground has `/dev/motion` open;
3. the user has said Allow in the page's own row under the canvas (`page/question.mjs`), asked when a program first opens the file. On an
   iPhone Safari's own prompt follows. The answer is the page's, both ways, until it is loaded again;
4. the page is seen.

A device no finger touches is not asked: there an open is ENODEV. A sensor that gives nothing within three seconds of listening is a No.

## What stops it

The program's end or its close of the file; the page hidden; the module disabled; a No, after which a reader is at the file's end. A
compromised userspace can hold the file open itself: after one Allow it gets what is under "gives out" for as long as the page is seen.
It cannot raise the rate or the precision, and cannot ask again after an answer. Before the answer it can open and close the file, so
that the row comes and goes.

## What that could tell an attacker

- Coarsely, how a person sits, walks or lies with the phone; that two sessions are on one moving phone.
- Published work guessed typed digits from orientation at 60 a second. Keys typed into the page are the userspace's already; another
  app hides the page. A keyboard in the other half of a split screen is the case that is left.

## What it rebuilds

The kernel image, whose result is pinned as the seed's kernel. The image inputs are the same with and without it (`sha256:fd2ab82a...`,
`npm run build:runtime` on this branch and on `swarm/wm-3d`, both from edf841846), so no other image is rebuilt except `dolly-docs`,
which carries two changed pages.

## Not tested, by reading only

- Everything of Safari: its prompt inside the click, and that the page asks no second time while that prompt is open.
- A real sensor's trembling and rate; what a touch PC without a sensor sends.
- The test's hidden page is `document.visibilityState` replaced by the test, not a tab put away.

## Known price

At a phone's 2,400 rows one thousandth moves the eye of a room by about 6 pixels, computed and not measured, which the room smooths.
Whether that is seen needs a hand and a phone.

## Left

Build the kernel, run `test/motion-browser.mjs` in Chrome and Firefox; the room with it; a real phone.
