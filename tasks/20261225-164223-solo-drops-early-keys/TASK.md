# solo drops the keys typed before its first window

- STATUS: OPEN
- PRIORITY: 160
- TAGS: cher,input

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What a person sees:** a page that is one program under `solo` (the terminal as the page, for one) has its picture, one types at once,
  and the first letters are missing.
- **Seen:** the terminal's browser test typed `echo $((6 * 7)) > FILE` and found FILE there but empty, which is what
  `cho ...` leaves. Chrome, a load of 70 to 80: 1 red of 6 on cher11's images, 2 of 8 on the new terminal (one of them looked at);
  Firefox red in its one run. That the letters were lost in solo is from its code and fits the empty file; the typed line itself was not seen.
- **From when to when** (`demos/cher/solo.mojo`, by reading):
  - Before solo holds the keys they go to the kernel's terminal, so to the shell that started solo. Not lost.
  - From then until the first program names its window, solo reads each key and has nobody to give it to: lost.
  - After that the window has them, also before it has drawn.
- **How long that is:** with the terminal started at the same time as solo, from solo's first printed line to the window: 0, 17, 20 and
  43 ms in four starts (Chrome, a load of about 70; a fifth had its window before the line). Short, but the test types a letter every
  few milliseconds; a person would seldom lose one there. It is as long as the program needs to its window: a program that takes three
  seconds loses three seconds of keys. On a quiet PC not measured. cher in the same way: 0 to 5 ms in four starts.
  Firefox, five starts each: solo 0 to 68 ms, cher 0 to 33 ms.
- **cher:** did the same until 9db5933e9, which cher11 has: it keeps up to 256 key records for its first window (native test
  `demos/cher/test/cher-tiles.mojo`). phone-shell has a home for its first window and was not looked at.
- **The test** waits for the terminal's own window since 28ae8b6fd (next/cher-after): green 10 of 10 in Chrome and 3 of 3 in Firefox. That
  only hides it.
- **The mend,** for the version after this one, on `next/solo-early-keys` (on top of `next/cher-after`): solo keeps up to 256 key
  records and gives them to its first window in order. `demos/cher/test/early-keys-browser.mjs` types a word before the window is
  there and one after, under solo and cher. On today's solo it is red in Chrome and Firefox: of "before" and "yz" only "yz" arrives.
  The new solo, built in tree-01e, is green in both, and cher's half too (once each). It is in `next/cher-after` since 229168303.
- **Done when:** that test is red on today's solo, green on the new one, in both browsers. That is so since 25 December.
