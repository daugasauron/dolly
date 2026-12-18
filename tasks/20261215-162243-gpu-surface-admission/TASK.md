# A child's gpu@0 surface hides its parent's before it has shown anything

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: gpu,core,display

Found by the home planner (16 December 2026, evidence in tasks/*-home-planner, ae7bb147e on
feature/home-planner-next; trace work/home-planner-test/build/freeze-1-stall.json.gz): Blender, run by the
app for a background render, opened gpu@0 with an offscreen context that asked for a 64x64 surface. The
kernel admits a descendant's surface over its parent's, so the page showed Blender's empty surface over
the app's for the whole render (40-48 s); the app kept presenting, hidden. The Blender port is fixed (an
offscreen context opens no surface); the rule stays: any child that opens a surface and never presents
hides its parent.

Question for the core batch: admit a surface over its parent's only once it has presented a frame (and
drop it back when it stops or closes), so a background child cannot blank the screen. Weigh against the
window contract v0 (cher), which may make the stacking rule moot; decide there.

Done when: decided, and if changed, a test where a child opens a surface without presenting and the
parent's frames stay visible.

## Closed (18 December 2026, 18:59)

Not done: undecided, no program has met it since.
