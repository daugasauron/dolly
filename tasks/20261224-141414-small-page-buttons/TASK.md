# The page's buttons are 26 pixels high under a finger

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: phone,input,host-modules,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Four demos (glass, marbles, pouring, horn) were to be played on an emulated phone. Their buttons, which the page draws from `dolly_touch_buttons`, can be tapped, but are small.

**Measured** (24 December, 14:05 to 14:10, Chrome's phone emulation, 844x390 at scale 3, touch). Every button of all four demos is 26 CSS pixels high and 51 to 104 wide, with 6 pixels between them. A finger's target is usually advised to be 44 (Apple) or 48 (Google) high; that is from memory, not looked up. Playwright's taps in the buttons' middles all arrived; nobody has tried with a finger.

**Where.** `host/input/input.mjs`, line 833 (at edf841846): `padding:0.2rem 0.6rem` for every button of the bar, whatever holds the pointer.

**What it would unlock.** Every program that names buttons, on a phone, without drawing its own.

**Ways to do it**
1. Where `(pointer: coarse)` matches, `min-height: 44px` for the bar's buttons. The canvas gets 18 pixels less, which programs learn as for any resize.
2. Leave them, and let each program draw its own: the same work many times over.

**On the PC too** (25 December): the coordinator, at 1920 wide, calls still-life's seven buttons tiny. They are the same 26 pixels there, letters of 15, under a picture 950 high. A program can't ask for larger ones; `dolly_touch_buttons` takes labels only. A size that follows the page's height, as the terminal's letters do, would serve both.

**How to know it's done.** On an emulated phone the buttons' boxes are at least 44 high; on a 1920x1080 page they can be read from a metre away (a guess: letters of 20).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
