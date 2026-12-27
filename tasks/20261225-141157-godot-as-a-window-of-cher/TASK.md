# Godot's editor as a window of cher: what goes into the common Godot build (01, 25 December 2026)

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: godot,cher,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

cher6 and cher8, Chrome on the card, 1600x900, one run each, PC busy.

**Is Ctrl lost in Godot? No.** godot-editor over the whole page, "zzk" in the project window's search field: Ctrl+A marked it all, and the
next letter replaced it (`scratch-01/env/cher6/f-ctl/`, pictures "quicka" and "j"). The driver sets the modifiers on every key
(`demos/godot/platform/display_server_dolly.cpp`, `set_modifiers`). Not checked: Ctrl in the editor itself, and by way of the X server.
- Ctrl+Q does nothing in the project window because upstream's key there is Command+Q (`editor/project_manager/project_manager.cpp`,
  `shortcut_input`: `KeyModifierMask::META | Key::Q`), on a PC too. The editor itself quits on Ctrl+Q (our test presses it).
- The "q" that 08 saw appear stays unexplained: Godot's text field takes no letter while Ctrl is down (`scene/gui/line_edit.cpp`).
- Ctrl+E on a marked project did nothing, once, in an X window. Our test (`demos/godot/test/godot-gpu-browser.mjs`) presses it again
  and again until it works, and `godot-editor-browser.mjs` does the same with Ctrl+Q ("one pressed at once after the click is not taken").
  So a key that is sometimes not taken is known to the tests and was never looked into. That is worth a look in the same build.
  The Edit button opened the project at the first click.

**Two tests hide a lost key.** `godot-gpu-browser.mjs` presses Ctrl+E every two seconds until the editor opens, and `godot-editor-browser.mjs`
Ctrl+Q every three seconds until the editor ends ("One pressed at once after the click is not taken, so it repeats"). They pass however many
presses Godot drops, so nobody has seen how many. Whoever takes the build: press once, find where the key goes (the driver's queue between its
reader thread and Godot's frame, the focus after a click, or a shortcut Godot ignores while something loads), and let the tests press once.

**"function signature mismatch" when its X window is closed.** What it writes, the last lines:

    WARNING: A Thread object is being destroyed without its completion having been realized.
    Please call wait_to_finish() on it to ensure correct cleanup.
         at: ~Thread (core/os/thread.cpp:118)
    dolly: process 138 failed: function signature mismatch

To get it: in cher6, `CHER_NAME=godot-editor /usr/share/cher/run x godot-editor > /tmp/g.log 2>&1`, wait for the project window, leader q,
`tail /tmp/g.log`. My guess: Xlib calls `exit` when its server goes, and Godot's destructors run while its threads do. Nothing is
lost by it, for the program is ending. A window's close should reach Godot as a question (unsaved work), which neither X in cher
nor this does: closing the window loses what was not saved.

**Time.** The project window is black for 35 to 50 s, and the editor of an empty project still showed Godot's logo 60 s after Edit. The editor
itself has not been seen open in a window of cher yet.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
