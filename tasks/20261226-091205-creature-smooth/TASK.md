# Share a creature: smooth, and finished

- STATUS: CLOSED
- PRIORITY: 325
- TAGS: release,demos

## The owner's words, 26 December 2026

> "Share a creature and let it run" I like the idea but now its slow and sluggish and buggy, it feel half baked.

## State, 26 December 2026

Not begun. First in charge: R5.

Replaces the decision to leave it out of this version (20261226-022328), if it becomes good. First a list of every fault a newcomer meets in ten minutes, with measurements of what is slow; then mend from the top.

## Decided, 26 December 2026: one program, and a creature is its strokes

The faults, with times, are at the end of tasks/20261224-033500-abbey-creature/TASK.md on `swarm/creature-4` (0087d906e). Most have one cause: Blender for the clay and Godot for the abbey, two large programs that start again at every change (52 to 54 s to the clay, 26 to 28 s to the abbey, 2.8 GB with both).

- The shaping moves into the abbey's own program, Godot. Blender leaves this demo. The clay stands in the abbey, one shapes it there, lets go, and it walks off: no wait and no change of place.
- A creature is kept as what made it: the body it began with and the list of strokes (place, direction, strength, colour). The same list gives the same creature again. That is some kilobytes instead of 10.6 MB, so it fits into a link.
- Sharing: a button copies the link; opening it shows that creature walking in, with "shape it on" beside it. Nothing is uploaded: the link is the creature. What arrives in a link is a stranger's: limits on its length and on every number in it.
- First a measured trial of the clay alone (points moved a second, delay from hand to clay, on the PC's card and at phone size), before the abbey is touched. If it does not stay under 16 ms a picture, say so and stop.

## Done when

A newcomer's ten minutes without a fault; no stop above 100 ms while it runs; sharing and opening a shared one work in Chrome, Firefox and at phone size; a card on the landing page.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.

10:40: the trial of the clay alone in Godot holds 60 pictures a second in Chrome and Firefox (204,096 points, on this PC, phone size emulated), and the same strokes give the same creature in 5 of 5 runs. Go given for the pull, the eyes, the abbey, then the link. Numbers: branch swarm/creature-5, 911d7e27b.

12:20: one program, no Blender, with walk and link: http://127.0.0.1:9503/play/ (swarm/creature-5, ef2d4faf2). Open: the plants vanish when the PC is busy, stops of up to 0.6 s while the abbey loads (2.5 s with an empty driver store), the suite test, a branch for the release. next/godot-once (fewer shaders before the first picture) waits for the next core round.

13:55: mended copy on http://127.0.0.1:9506/play/ (branch swarm/creature-round, 0b8f5aa34): the plants stay (seen by the coordinator in Chrome, by the agent in both browsers), longest pause before the walk 0.19 s in three plays a browser, no large download on a phone before a tap. Goes on top of the catalog; the card stays only if green in both browsers by about 22:00 and at the freeze.

## Closed, 26 December 2026

Dropped: "still feels half baked so I want to put it aside" (the owner, 26 December, 18:12). It stays in git.
