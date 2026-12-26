# On a phone, a program that fills the page leaves a whole row to Save (R3, 26 December 2026)

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: input,touch,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- PRIORITY: 200
- TAGS: input,touch,unlock

For the version after 0.1.12, on the coordinator's word.

**Found.** Since the merge of `next/phone-save`, the page's row below the picture stays for one button, Save, also under a program that has the
display to itself and reads the fingers itself, such as a game. Before, the row went away there and the picture filled the page.
`demos/cher/test/sdl-cher-browser.mjs` showed it by failing.

**Decided for 0.1.12.** It stays as merged: on a phone Save is the only way not to lose one's work, and one row of height is a fair price.

**When it shows** (`showBar` in `host/input/input.mjs`; read, not measured here): only where nothing on the device can hover, after a finger has
been lifted from the page, in an image with `snapshot@0`, and not in a window clearly smaller than the screen. A page may hide the row itself:
the forest does, with `#buttons { display: none }`.

**Wanted.** Under a program that fills the page, Save sits behind a small mark at the edge instead of a row, and the picture has the whole page again.

**To settle on the way:**

- The mark lies over the program's picture. A finger on it must not reach the program as well, and one that starts in the program and slides over
  it must stay the program's.
- The picture's size must not change when the mark comes, so a finger that rests is not moved (the task on a finger in a resize).
- It must not lie where the phone's own edge gestures begin.
- cher and enya have buttons of their own in the row, and enya's text says that Save is in the row below the picture: there it stays.

**Done when** the picture is as high as the page on a phone under such a program, Save is still reached with one finger, `test/phone-save-browser.mjs`
and `demos/cher/test/sdl-cher-browser.mjs` say so in Chrome and Firefox, and a page with a mouse still has neither row nor mark.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
