# An input record doesn't say when it happened, so a click during a slow frame isn't one

- STATUS: CLOSED
- PRIORITY: 220
- TAGS: input,host-modules,cher,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Six windows of these days (thought, strata, every-byte, every-moment, time-block, and any that lets one both click and drag) tell a click from a hold by the time between press and release. The record of
`input@0` has a type, a place, keys and pressure, but no time. So the program takes its own clock when it reads the record, and it reads between two frames. While a frame takes long, the release is read a frame later, and a click of 50 ms looks like a
hold: nothing happens, and one clicks again.

**Measured** (24 December). Nothing yet: this is from reading the five programs and the record, found while a scripted click on `thought`'s wall opened no card. With the limit at 1.5 s instead of 0.35 that click failed once more, so there the
time was not the cause, and the same click worked in the next runs. How often a frame longer than 350 ms takes a click in Dolly is not known; pictures of 20 to 50 ms are usual, over a second while a model computes.

**Gone round.** The limit is 1.5 s now in all five: a still finger that stays down long also clicks, so a long press can't mean something of its own.

**What it would unlock.** Long press and double click told rightly on a slow phone, the speed of a fling, drawing with a pen at even speed, a rhythm game's hits: all these want the time at which the browser saw it, not when the program woke.

**Ways to do it**
1. The record has no room beside its 88 bytes for key, code and text, but a POINTER uses none of these: the browser's `event.timeStamp` in microseconds could stand there. No longer record, the same for old programs.
2. A new version of the record with a time for every type.
3. cher, solo and tina pass on whatever comes; a time that the manager takes would only be a little better than the program's.

**How to know it's done.** A program that sleeps 500 ms after each record is sent a click of 50 ms and prints 45 to 60 ms.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
