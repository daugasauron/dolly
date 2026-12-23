# Of sixteen recent mends six have no test, and the Mojo tests that guard two more are run by nobody

- STATUS: OPEN
- PRIORITY: 160
- TAGS: audit,test,cher,gpu

## State
Found by reading, 24 December 2026, at main 4a8ea7f9a. Nothing is changed. Sixteen mends of 14 to 22 December in `page/`, `kernel/`, `programs/`, `host/` and `demos/cher`. "Fails without it" was run in a copy where it says so, else read.

## The finding
**The test fails without the mend, as it should:**
- run: 73d606018 (`..;` in a path), 1297fa161 (thread's wait), f071f055a (poll's count)
- read: 27b9d7117 (module compiled twice), 19a9bf128 (amy remove), 9ceaa4090 (a call that ends its caller), be49e0cc8 (lost surface, in Chrome), 791df4c48 (queue writes)

**The test is right and nobody runs it.** No script, recipe or `package.json` names a Mojo test:
- 5a79f6fb3 (cher's swipe): `demos/cher/test/cher-desk.mojo` fails without it (run).
- 5c2b74b1d (a screen larger than the display): `demos/tina/test/bindings.mojo` calls `fit` by itself. The fault was that cher, phone-shell and solo did not; were one to read its records past `Input.read` again, no test would say so. Its second half, no frame for a refused size, has none.

Nine such files pass natively today in 112 seconds on two cores, nearly all of it compiling: five of aretha's, two of tina's, `cher-desk`, `phone-desk`. A tenth, `demos/whitney/test/text.mojo`, needs a font and an object file. Not tried: the Mojo terminal's four.

**No test:**

| Mend | What would come back unseen |
| --- | --- |
| 206fd8642 | one program's flood of small calls holds the kernel from all others (25 ms for a frame's write instead of 4) |
| 41653baaf | a page's frame retires all presents: programs run faster than the page. This line was changed the wrong way once already (3d8304f1c), and it took a round to notice |
| caa619485 | cher polls each millisecond while a program covers it |
| 096630158 | cher sorts every frame time since its start: a stutter that grows over hours |
| 5cc136143 | packs read in 16 KiB pieces: installs fail on an iPhone. The test that shows it (`landing-browser.mjs webkit`) runs only when asked for, and passed in 5 of 20 runs without the mend |
| 927adb5b9 | solo ends when a present fails, or shows a window's old size |

Four of the six are about time or growth. The tests ask whether a thing comes out right, seldom how often or how long.

## Ways to reconcile
Recommended:
1. The Mojo tests in one `demos/mojo.test.mjs`-like file that `npm run test:source` finds, skipped with a word where no `mojo` is on the machine. The compiled programs kept by the sources' hash, so that they cost seconds. No rebuild.
2. 41653baaf: a count in `gpu-boundary.mjs`: three presents, one page frame, one retired. It is the one that was already undone once.
3. 206fd8642: a unit test of the doorbell's order beside `process-thread-start.test.mjs`: after sixteen answers in a row another thread's bell comes first. Counted, not timed.
4. caa619485: cher's own count of frames and polls while covered, read from its state file.
Leave 096630158 (the list is gone, `FrameTimes` cannot grow) and 5cc136143 (WebKit's room is random). 927adb5b9 goes with A5-lost-device-nobody-comes-back.

## Done when
Undoing 5a79f6fb3, 41653baaf or 206fd8642 in a copy makes `npm run test:source` or the GPU stage fail.
