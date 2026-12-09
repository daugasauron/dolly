# Voxel Flyover: climbing straight up, the view still looks down and around freely

- STATUS: OPEN
- PRIORITY: 240
- TAGS: flyover,godot,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "When going like straight up the camera angle is limiting, I want to
be able to go up and look around more it feels a bit strange at the moment, basically I want to be
able to go straight up, but still look down, and look around more while doing it. Small nitpick
but I want the change."

Where (demos/godot/voxel-flyover/main.gd):
- The flyer's pitch stops at `STEEPEST` (1.5 rad, 86 degrees): not straight up.
- The mouse's (or a finger's) look turns the view around the world's up and over or under the
  flyer, its vertical part clamped to `seen_pitch ± 1.5` (`looked_round`, near line 2305): climbing
  at 86 degrees the clamp is [0, 3.0], so the view cannot turn below the flyer's own heading, and
  the ground under it stays out of sight.
- Let go (`not helm`), the look springs back to the flyer's heading (`look` toward zero, 2 a second).

To decide: the look's frame near vertical (turning about the world's up degenerates there; the
flyer's own axes or the planet's normal), so the view can turn to straight down and all the way
around while the flyer climbs straight up, without flipping as it passes the vertical.

## Done when

- The flyer climbs straight up (90 degrees), and meanwhile the mouse and a finger turn the view down
  to the ground under it and a full turn around, smoothly through the vertical, in both browsers.
- Level flight and the tour feel as before; the flyover tests (godot-flyover, its touch test) pass,
  10 of 10 alone per browser for any changed test.
