# whitney's programs can't get a second finger, though cher passes it

- STATUS: OPEN
- PRIORITY: 140
- TAGS: cher,phone

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Two fingers were to bring the city of `/rise/` nearer on a phone. With cher's commit that passes every finger (5bf23d9c5 on `next/cher`, with 44fd027e3 and b264b61a9) the view still only turned.

**Measured** (25 December, 13:08, Chrome's phone emulation, 390x844 at scale 3, the image `rise` of `scratch-02/rise-7`, whose cher, tina and whitney were built with the three commits): four pinches in one run, none came nearer; the view turned by what the first finger moved. The generic finger pass at 844x390 showed the same.

**Where** (read). The same commit makes `tina_window_read` leave further fingers out, so that programs that know one pointer are safe, and adds `tina_window_read_contacts` for the others. whitney reads through the first (`demos/whitney/whitney/window.mojo`, `read`) and had no counterpart of the second.

**Written** and accepted by the coordinator: 2b0a2df46 on `swarm/whitney-contacts`, one commit on `next/cher` for 01 to merge. `whitney_read_contacts` in `whitney.h` and `abi.mojo`, `Window.read_contacts` in `window.mojo`; `whitney_read` is as it was.

**Checked** (25 December, 13:44 to 13:50): in `/rise/` two fingers bring the city nearer and take it away, at 390x844 and 844x390. whitney's new test step, two fingers under cher on a phone's page, passed once in Chromium and once in Firefox, against the whitney built from `swarm/build-city`; the commit itself has not been built on `next/cher`.

**What it would unlock.** Two fingers in every program on whitney, with one word changed in the program.

**How to know it's done.** Two fingers apart in `/rise/` on an emulated phone bring the city nearer; a program that calls `whitney_read` still sees one pointer.
