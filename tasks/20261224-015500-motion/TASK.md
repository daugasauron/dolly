# motion@0: how a phone is held, for the owner to judge

- STATUS: OPEN
- PRIORITY: 40
- TAGS: core,security

## State

24 December 2026: written on `swarm/motion-0`, its angles checked in Node. Not built, not run in a browser, on no phone.
A new host module is the owner's decision: this page is what there is to decide.

## What it is

`/dev/motion`, a file of lines: `x y z w`, the turn of the screen in the room in thousandths. A program that draws a
space (`demos/shakira`) can make the phone's screen a hole into it: turn the phone and you look round the edge.
A module like `touch@0`, with no import, no process operation and no C library: `cat /dev/motion` shows it.

## What the page gives out

- The turn alone, from the browser's `deviceorientation`: four whole numbers from -1000 to 1000, so to about a tenth of a
  degree, at most 60 a second, the newest one only.
- Not given: acceleration, turning rate, their sensors' names or rates. The heading is whatever `alpha` is: an iPhone's
  starts anywhere, Android's may be tied to where the phone stood when the page opened. `deviceorientationabsolute`, the
  compass, is not listened to.

## When it gives

All of these at once, else the page has no listener at all:

1. the image declares `motion@0`, or enabled it with `nena@0` on a page that has it;
2. a program of the foreground has `/dev/motion` open, and has not closed it or ended;
3. the browser allowed it. Safari asks the user, and only at a tap: the page asks at the next tap on the canvas, once a page.
   **Chrome and Firefox on Android ask nobody.** There, 1 and 2 are the only consent;
4. the page is seen, on `https`, and not in a frame whose embedder withheld the sensors.

## What stops it

The program's end or its close of the file (the kernel clears the lease word, the page takes its listener away); the page
hidden; the module disabled. What a compromised userspace can do: hold the lease word itself, so that (2) falls away. It then
gets what is under "gives out" for as long as the page is seen, and no more. It cannot raise the rate or the precision, which
are the page's.

## What that could tell an attacker

- Coarsely, how a person sits, walks or lies with the phone; that two sessions are on one moving phone.
- Published work guessed typed digits from orientation at 60 a second. Here the keys typed into the page are the userspace's
  already; those typed into *another* app are not reachable, because the page is then hidden. A keyboard in another tab of a
  split screen is the case that is left. 20 a second and a whole degree would weaken it, and a program can smooth that.
- Telling a phone apart by its sensor's error needs raw rates and acceleration, which are not given.

## To decide

1. Whether Dolly has this at all. Without it, a finger turns the room as well.
2. Whether the page asks by itself where the browser does not (Android): a line in its bar, "This program wants to know how
   you hold the phone", with Allow. Recommended: yes, then the consent is the same on every phone.
3. The rate and the rounding. Written as 60 and a tenth of a degree.

## Left

- The question of 2, if wanted. The build of the kernel (`npm run build:runtime`; by the pattern of `touch@0`'s first commit
  the images' inputs stay, which is to be measured).
- A test: `deviceorientation` events in Chromium (CDP `DeviceOrientation.setDeviceOrientationOverride`) with nothing open give
  no listener and no count; opened, they give lines; closed or hidden, they stop; a page without the module has no `/dev/motion`
  that opens; a second process beside the foreground is refused.
- `shakira` reads it.
