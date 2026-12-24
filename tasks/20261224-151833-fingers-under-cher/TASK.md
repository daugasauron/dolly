# Under cher the first line a finger draws is bent, and a second finger is lost

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: phone,cher,input

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Demos in a window of cher that are drawn on or steered with fingers: cutout, moby, findformula, winnable (`swarm/tool-phone-2`).

**Measured** (24 December, Chrome's phone emulation, 390x844 and 844x390, scale 3, touch)
- *The first line.* With the very first touch of the page a line drawn gets a jump near its beginning: seen in moby, findformula and cutout, where the piece then came off wrongly. After one tap anywhere, the same line is right, in cutout both ways up.
- *The second finger.* In winnable the arrow was held and 0.25 s later "Jump" pressed with a second finger: the arrow lit, Jump did not, and the figure ran without jumping. Jump alone works. So nobody can jump while running.

**Where** (read)
- `demos/cher/cher.mojo`, line 341: the first record of a finger makes cher show its "keys" button. The page then shows its bar (36 px) while the finger is still down, so the program's window gets lower in the middle of the line, and a picture that is centred or fitted moves under the finger. The page itself avoids just that: "a press and its release land in one layout" (`host/input/input.mjs`, `pointerSeen`).
- `demos/cher/cher.mojo`, line 107: a record of any finger but the one followed is left out. `aretha`'s pointer record has a contact, so it could carry several.

**What it would take.** In cher alone, no core:
1. Ask for the button when the first finger is lifted, not when it lands.
2. Pass further fingers on as pointer records with their own contact, to the window the first one is in. cher's own gestures stay with the first. Programs that know one pointer must go on ignoring the rest: aretha's record says which is the primary one.

**How to know it's done.** On the emulated phone the first stroke in `/moby/` has no jump. In `/winnable/` the arrow and Jump are both lit under two fingers.

**The second finger** has a task of its own, `20261224-142706-one-finger-in-a-window`; winnable is one more case of it. This task is the bent first line.

**The way round in a demo, until then.** While a stroke is held, a program keeps its picture where it was and fits it to the new size only when the finger lifts; an arrow runs until the next press, so one finger is enough; or it runs without cher and reads `touch@0` itself, which gives every finger.

Closed 25 December 2026, not done: the bent first line is 20261224-022537-first-tap-on-a-phone, the second finger 20261224-142706-one-finger-in-a-window.
