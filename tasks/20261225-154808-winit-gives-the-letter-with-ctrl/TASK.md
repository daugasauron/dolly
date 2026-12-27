# winit's Dolly driver gives a key's letter although Ctrl is held

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: input,rust,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

`demos/craft/platform/winit/event_loop.rs`, `KeyEvent.text`: read on 25 December 2026, no program seen to suffer. egui drops it (`!is_cmd` in egui-winit, in all four Craft trees). A winit program without egui would type an "e" at Ctrl+E, as Godot did; the mend is no text while Ctrl or Meta is held.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
