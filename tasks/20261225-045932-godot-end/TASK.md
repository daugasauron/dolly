# A Godot that has finished its cleaning up and does not end (25 December, night)

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: godot,runtime,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Seen on the emulated phone page of the creature, build fd29c4444 of tree-06e: `get_tree().quit()`, Godot prints all it prints last
("15 ObjectDB instances were leaked at exit"), and the shell that waits for it waits on, 35 s and more. 3 times of 4 (load 26 to 34).
Creature 12, the same script: 4 times of 4 it ended, clay after 6.3 to 7.1 s (load 21 to 24).

The cause on our side: a script function (`wear`: reads a file, fills arrays, makes a mesh and sets shader parameters) run once with
`WorkerThreadPool.add_task` in `_ready` and awaited there with `wait_for_task_completion`. In turn in one session at 03:00, two times, before the
game with the stone was written: the pack without it ended after `quit()` and the next run began; the pack with it struck its stone and nothing
came after it, in 200 s and more. I took that for a cut log then. So with it 5 of 6 hung, without it 0 of 6 there and in creature 12.
Script on the pool that only computes (the sounds) does not do it: 6 runs of 6 ended.
Guess: it is the calls into the renderer from the pool's thread, or the order in which the pool and the renderer are taken down.

The creature no longer does it, and ends itself with `OS.kill(OS.get_process_id())`: 14 ways back of 14 upright.

Not known: which threads still live and where they wait.

To repeat: `git checkout fd29c4444` in a tree of its own, build the image `creature`, then
`STAYS=5000 bash creature/look.sh TREE "back.mjs back 4"` in scratch-06 (WALK, A NEW ONE, from an empty profile each time; it prints STUCK
with the end of /tmp/creature.log).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
