# Godot has the graphics card compile pipelines it never uses (06, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 125
- TAGS: godot,speed,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Need.** Godot asks for the pipelines of all its effects at its start, and our driver passes each on at once. Most are never bound.
It is a change to Godot's driver (`demos/godot/platform/rendering_device_driver_webgpu.cpp`): it rebuilds `godot`, `godot-editor` and the
images made of them, and nothing in the core. It is written on `next/godot-once` (2edc337d3), type-checked, **not built and not run**.

**Counted** (Chrome on the RTX card, one run each; does not depend on the load)

| | asked for | bound |
| --- | --- | --- |
| the bell's abbey, up to its first pictures | 312 | 51 |
| the editor with a small 3D project, 150 s | 291 | 71 (65 different ones) |

Three groups of the abbey's unused ones took 4.5, 6.2 and 0.6 s to compile (load about 90).

**Timed**, with a stand-in for the change in the page: `scratch-06/bell/lazy.js` keeps back each pipeline that an earlier play had not used and
makes it, waiting, when it is first set. One run each, the PC busy with others' builds. "Empty" and "kept" are the graphics driver's cache;
the browser's own cache was always empty.

| abbey, seconds after HANG | load | first load step | first light begins | seen |
| --- | --- | --- | --- | --- |
| empty, as it is | 59 to 51 | 45.3 | 60.2 | 117.7 |
| nearly empty (a failed play had used it), kept back | 51 to 48 | 24.3 | 39.3 | 77.7 |
| kept, as it is | 48 to 47 | 29.1 | 39.9 | 49.5 |
| empty, kept back | 100 to 121 | 69.6 | 97.5 | not within 150 |
| kept, kept back | 121 to 78 | 55.6 | 73.1 | 128.7 |

| editor, the project's scene seen (pictures 5 s apart) | load | seconds after opening |
| --- | --- | --- |
| empty, as it is | 47 to 59 | 117 |
| empty, kept back | 59 to 47 | 68 |
| kept, as it is | 47 to 70 | 33 |
| kept, kept back | 78 to 92 | 133 |
| kept, kept back | 70 to 106 | not within 146 |

- With an empty cache there is one pair for each program at a like load, and both are faster with the change. That is two pairs, no more.
- With a kept cache nothing is shown: the held runs fell into a far higher load. Four plays in turns are ready for a quiet PC:
  `bash work/swarm/scratch-06/bell/tonight.sh`, about 13 minutes.

**What it costs in hitches**, in the 45 s after the abbey is seen (the view turned, night and bell pressed)

| | pictures | over 100 ms | longest |
| --- | --- | --- | --- |
| empty, as it is | 614 | 143 | 392 ms |
| kept, as it is | 616 | 158 | 550 ms |
| nearly empty, kept back | 840 | 47 | 972 ms |
| kept, kept back (higher load) | 774 | 58 | 2387 ms |

42 pipelines were made at first use, 39 of them before the abbey was seen, and 3 between 3 and 10 s after. Each run has one long gap that begins 8.0 to
8.6 s after the abbey is seen. It is there without the change, when every pipeline was made long before, so making pipelines late is not its cause.
The bell's solver is not either: in the third run it had ended before. In the play that is about when the first turn of the view ends, so something seen
for the first time is my guess. `scratch-06/bell/gap.sh` (6 minutes) records what the card is asked for around it, with the view turned and left alone.

**A fact about gpu@0, not a request.** A batch is answered as a whole. The Worker makes a batch's pipelines side by side and waits for them before the
batch first sets one and at its end, and no program is told of a single pipeline. So Godot cannot leave an object out until its pipeline is there: that
would take a change of the Worker, which is core. What it costs here: the pipelines first bound in one frame are compiled together and that frame waits
for the slowest. In the stand-in they were made one after another, so the driver's change should wait less at first light than the runs above (guess).

**Not looked at:** Firefox, a phone, a second visit with the browser's own cache.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
