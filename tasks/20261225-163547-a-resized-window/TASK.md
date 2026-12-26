# A window's picture is dropped before its manager was given the next one (whitney)

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: cher,mojo,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

"Dolly GPU: record 0 (opcode 55): Invalid GPU resource handle" stands in the console when a whitney window changes size
(machine and every-byte, 25 December: once at most phone starts, up to several times while an edge is dragged). Nothing is lost but
a frame, and the page's console says error.

What is known from the code (swarm/machine, a233af330):

- Opcode 55 is the import of another program's buffer (`host/gpu/worker.mjs`, DOLLY_GPU_IMPORT). That text, and not "GPU
  surface handle", means: the owner is alive, its buffer is gone.
- `whitney/window.mojo`, `resize`: `compositor.resize` replaces the screen's buffer at once. The manager is given the new
  handle at the next `show`. A manager that takes up the old handle between the two finds nothing.
- `cher.mojo` knows it: "A handle that names no buffer of its size (a resize on its way): its file meanwhile", and catches it.
  The page has written the error by then.

Wish, in whitney: keep the old screen until `show` has given the manager the new one.

Tried in the machine (768b824c1): it holds the old screen's buffer itself until the next resize. "Invalid GPU resource handle" did
not come in the seven plays of the new build whose console was logged. In one of them, an upright phone's start, the same opcode 55
now says "GPU surface size": the old buffer is there, but the manager asks for it at the new size. So the guess holds, and keeping
the buffer is only half: `show` must give handle and size together, and the manager must not ask before that. No edge was dragged
in these plays.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
