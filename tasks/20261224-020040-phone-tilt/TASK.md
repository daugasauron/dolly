# A program cannot know how the phone is held

- STATUS: OPEN
- PRIORITY: 120
- TAGS: phone,boundary,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done.** The room of windows (`swarm/wm-3d`) should be a space behind the phone's glass: tilt the phone and you look round
the edge of the screen. No host module gives a phone's orientation, so a finger has to turn the room.

**Measured.** Nothing: there is no path, so there is no number. Command that shows it: `ls /dev` in any image has `touch` and no `motion`.

**Where.** `host/manifests.mjs` lists every module; none listens to `deviceorientation`.

**What it would unlock.** Rooms seen through the screen, games steered by tilt, levels and marble tables, a phone as a pointer.
How many demos is a guess; two of ours (the room, `demos/fingers`' instruments) would use it at once.

**Ways to do it.**
1. `motion@0`, a mailbox module like `touch@0`, that gives the file `/dev/motion`: lines of a turn, `x y z w`, in thousandths, 60 a second,
   only while a foreground program has the file open and the page is seen. No import, no process operation, no C library. Written and committed on
   `swarm/motion-0` (e45134e49), 160 lines, never built. By the pattern of `touch@0`'s first commit (0d54a4f20: "Packaged as libdolly-touch, so
   the seed is unchanged") it rebuilds the kernel and no image; that is a guess for this one until it is built.
2. The same through `input@0`'s records: smaller in code, but every program that reads input would carry it.

The page allows something new: what it gives out, when, what stops it and what an attacker could read from it are in
`tasks/20261224-015500-motion/TASK.md` on that branch. The owner decides three things there: whether to have it, whether the page asks by itself on
Android (Safari asks the user, Chrome and Firefox there ask nobody), and the rate and rounding.

**How to know it's done.** In Chromium with an overridden orientation (CDP `DeviceOrientation.setDeviceOrientationOverride`): nothing open, no
listener and no count; opened, lines; closed or hidden, they stop; a page without the module refuses the open.
