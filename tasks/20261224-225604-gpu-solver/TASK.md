# What a solver on the card met in gpu@0 (agent 04, 24 December)

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: gpu,docs,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`grown` solves up to a million cells by finite elements and a multigrid cycle, some 60 compute passes a round, three
rounds a picture. gpu@0 carries it: no fault of the module, four things that cost time to find.

1. DISPATCH as one record (COMPUTE, 8) refuses a pipeline made with an explicit layout; with BEGIN_COMPUTE_PASS,
   SET_PIPELINE, SET_BIND_GROUP, DISPATCH, END it works. The refusal says nothing of the reason. Textures of three
   dimensions need explicit layouts, so whoever takes them meets this.
2. SUBMIT without any work before it is an error, though in WebGPU an empty submission is allowed.
3. At most 256 records a packet without LARGE_BATCH: a pass is five records, so 51 passes. Not in the header beside SUBMIT.
4. A binding a shader doesn't use is dropped by the automatic layout, and the bind group that names it is refused. That is
   WebGPU's own rule; the message should name the binding.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
