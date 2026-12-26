# While Blender or Godot has the page there is no way back to cher but quitting it

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: cher,blender,godot,display,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(01, 25 December 2026, from the sources and two plays of cher5; put together by the coordinator)

**What one sees.** In cher, Blender opens from the finder and fills the page. The backquote is then Blender's own, the page's "keys" button belongs to its lease, and no key reaches cher: other workspaces are out of reach until one quits (Ctrl+Q in Blender). On a phone, by the source: Blender never asks for `touch@0`, so the fingers and the page's "keys" button still go to cher, which cannot draw, and Blender gets no finger at all; to be played on an emulated phone. Godot's editor does ask for `touch@0`.

**Why.** The leases of screen, keys and fingers are stacks, and only the topmost reads. A lease goes on top only for a descendant of the one there; cher is Blender's ancestor. The covered program would keep its lease and its surface and may go on presenting; only a new program that does not descend from the shown one is refused.

**Decided 25 December** (coordinator): no new rule in the core. A program is to be a window of cher's, as SDL's programs are already; then the leader, the bar, the workspaces and the phone's button work without a word about the page.

1. Now, without a build: Blender and Godot open as X windows where there is an X server, so they can run in one inside cher like the office programs. Each frame is read back from the card and goes through X; how slow that is gets measured (one play queued). If it is good enough to work in, it is the default in cher.
2. For their next builds: a window surface in Blender's and Godot's own Dolly drivers, as in SDL's, so that a frame stays on the card.
3. Until then cher says beforehand: "blender takes the whole page; quit it to come back".

**How to know it's done.** Blender on workspace 2, the terminal on 1, and back and forth by the leader key and by a finger; the frame rate of Blender's viewport in the window beside that on the whole page.

**Godot has no way back at all** (08, 25 December, cher6, one run, looked at in pictures): in its project window Ctrl+Q and the leader's q both type a "q" into the search field. Only loading the page anew ends it. Decided: the next copy opens godot-editor as an X window on a workspace of its own, or not at all, until it is a window of cher.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
