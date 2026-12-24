# The first tap on a phone moves the page under the finger

- STATUS: OPEN
- PRIORITY: 230
- TAGS: phone,display,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

**Mended for cher on `round/speed`, 25 December:** cher asks for the page's keys button when the first finger has lifted, not when it lands, so the
frame keeps its size under that finger. It still gets shorter once afterwards. `cher-touch-browser.mjs` holds the first finger for a second and looks
for the button; passed in Chrome's phone emulation and in Firefox. **Open:** the page's own row of keys without cher; a real phone.

## The finding

**What was to be done, and what stopped it.** On a phone somebody taps a tool in the composer and it should fall into the box. The very first tap did nothing. The page shows its row of keys (Esc, Tab, Ctrl, arrows, Keyboard) only once a finger has been seen, that is, while that finger is still down. The picture gets shorter, everything in it moves, and the finger that never moved arrives at the program at another place. A program that tells a tap from a drag by the distance takes it for a drag.

**Measured.** Chrome's phone mode, Pixel 7: after the first tap the picture is about 90 device pixels lower than before (34 CSS pixels) and the rows of the composer stand 41 higher (pictures of 02:20 in `work/swarm/scratch-03/compose-shots/`: `compose-chromium-phone-asked.png` before, `compose-chromium-phone-failed.png` after). One run, one lost tap; not repeated yet. The test sends exactly one touch down and one touch up at the same point, 40 ms apart.

**Where.** The page, not the kernel: the buttons' row appears on the first touch (`demos/cher/test/phone-shell-browser.mjs` relies on it: "A finger has been seen: on a phone the page shows its Keyboard"). cher then gets a new screen size and every window is laid out again.

**What it would unlock.** The first impression of every sandbox on a phone. It is the tap by which somebody decides whether the thing works.

**Ways to do it**
1. Show the row from the start where the browser says the main pointer is a finger (`matchMedia("(pointer: coarse)")`), before any program starts. Page side only. It costs those 90 pixels also for who never needs a key.
2. Show it only after the finger has lifted, and send the finger's end with the size its beginning had. Page side only, no pixels lost before the first touch; the picture still jumps once.

**How to know it's done.** In phone mode the first tap on a row of `swarm/compose`'s list picks the tool, twenty fresh starts out of twenty, with the way round in the program (only moves count as a drag) taken out.

**Seen again** (25 December, 03:41, Chrome's emulation 390x844 at scale 3): in "Sing a glass to pieces" the line one has to meet with the finger moved from y 187 to 179 when the row came. In "A world made of twenty lines of C" a second tap, aimed at where a button had been, missed it.

**Also from** 20261221-170109-key-bar-relayout, closed as the same thing: the landing's home lays itself out again under the first touch.

**Where it is today** (read in main at c60a8a39a, 25 December): the second way is done in the page, which waits until the finger lifts
(`host/input/input.mjs`, `pointerSeen`). cher does not wait: it asks for its "keys" button with the first record of a finger (`demos/cher/cher.mojo:333`).
So for programs under cher the mend is there: ask when the first finger lifts.

**Also from** 20261224-151833-fingers-under-cher, closed as the same thing: in moby, find the formula and cutout the first line drawn gets a jump near its
beginning; after one tap anywhere the same line is right. It is done when the first stroke in `/moby/` has no jump.
