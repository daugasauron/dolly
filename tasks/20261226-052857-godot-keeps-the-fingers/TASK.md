# Godot keeps the fingers while a program it started has the page

- STATUS: OPEN
- PRIORITY: 110
- TAGS: godot,touch,phone

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**Seen:** The Sleepers' copy five in Chrome's phone shape (390x844, 26 December). With Blender on the page a finger's drag over the
head moved the walker behind it, not the head. The same pull by mouse took.

**Why:** `demos/godot/platform/display_server_dolly.cpp` acquires touch@0 once, at the window's start (line 620), and releases it only
at the end (line 709). display@0 and input@0 go to the program started over it; the touch lease stays with Godot, because a program
that never asks for it (Blender) does not take it over. While a lease is held no finger is the pointer.

**Need:** Godot releases touch@0 when another program's window covers its own and acquires it again when it is back. Then a finger is
the page's pointer for a program that knows only the mouse. It rebuilds Godot and what installs it.

**Until then:** The Sleepers has a bridge of its own (`demos/sleepers/fingers.c` and `hands` in `models/shape.py`): a child takes the
lease and Blender gets the first finger as simulated mouse events. It costs the mouse and the keys in Blender for that visit, and it is
no answer for another program. With the need met, both go.
