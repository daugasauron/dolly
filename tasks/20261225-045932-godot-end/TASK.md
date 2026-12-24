# A Godot that has finished its cleaning up and does not end (25 December, night)

- STATUS: OPEN
- PRIORITY: 120
- TAGS: godot,runtime

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

Seen on the emulated phone page of the creature, build fd29c4444 of tree-06e: `get_tree().quit()`, Godot prints all it prints last
("15 ObjectDB instances were leaked at exit"), and the shell that waits for it waits on, 35 s and more. 3 times of 4 (load 26 to 34).
Creature 12, the same script: 4 times of 4 it ended, clay after 6.3 to 7.1 s (load 21 to 24).

Between the two: a script function (`wear`: reads a file, fills arrays, makes a mesh and sets shader parameters) run once with
`WorkerThreadPool.add_task` in `_ready`, and awaited there with `wait_for_task_completion`; and the game with the stone. Which of the two it is
was not separated: the build after it left out the first and ends the process with `OS.kill(OS.get_process_id())`.
Guess: the first. Creature 12 also runs script on the pool (its sounds), but on nothing of the renderer.

Not known: which threads still live and where they wait.

To repeat: `git checkout fd29c4444` in a tree of its own, build the image `creature`, then
`STAYS=5000 bash creature/look.sh TREE "back.mjs back 4"` in scratch-06 (WALK, A NEW ONE, from an empty profile each time; it prints STUCK
with the end of /tmp/creature.log).
