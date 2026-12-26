# Blender and Godot as windows of cher: ten lines (01, 25 December 2026; read, not built; 06 to judge)

- STATUS: CLOSED
- PRIORITY: 210
- TAGS: cher,blender,godot,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

1. SDL's driver today (`demos/sdl2/SDL_dollyvideo.c`, 730 lines): with `DOLLY_WINDOWS` set it opens a tina window (`tina_window_open`),
   writes changed rows into its frame file (`tina_window_rows`, `tina_window_damage`) and reads input records (`tina_window_read`).
2. No texture is shared. A frame drawn on gpu@0 goes to an offscreen surface of libdolly-gpu's, which reads it back and calls the program's
   `dolly_gpu_window_frame`; SDL writes it to the frame file and cher uploads it again (task 20261224-021909, open).
3. Blender and Godot have that same hook already, for X: `demos/x11/x11-window` (`x11_window_open`, `_next_event`, `_present`, `_resize`,
   `_set_title`, `_set_cursor`, `_set_pointer_relative`, clipboard), whose records are input@0's. Both drivers use it wherever
   `x11_window_display()` names something, and nothing else of X.
4. So the small shared C file is a second implementation of `x11-window.h` over tina: some 150 lines (an estimate), chosen inside the library when
   `DOLLY_WINDOWS` is set; aretha's records are input@0's already, a RESIZE becomes `X11_WINDOW_EVENT_SIZE`, a CLOSE `_CLOSE`.
5. Lines in Blender: none, or the one that asks for 1280x720 at first. In Godot: none in the driver. Both need a relink, so their builds.
   To settle: the clipboard then is clipboard@0 instead of a selection; the name `x11-window` would be wrong (`dolly-window`).
6. What that buys: no X server, the leader, workspaces, the bar and a phone's fingers. A finger beyond the first needs the contact number that
   aretha's records carry and input@0's do not; Blender has no use for it, Godot has.
7. What it does not buy: the read-back stays, so speed is that of today's X window less one copy.
8. The fast step is separate and serves SDL, Blender and Godot at once: libdolly-gpu gives its offscreen surface as an aretha `surface` handle in
   place of the read-back (20261224-021909). That is in `host/gpu/client.c`, the core, so for a core round.
9. Order: measure Blender in an X window now (no build); the shared file with their next builds; the handle with the next core round.

### Judgement of 06 (25 December 2026; read in both drivers, recipes and `tina.h`; nothing built or tried)

1. So it is: both drivers reach X through `x11-window.h` alone, and `x11_window_display()` picks the way. A second implementation behind it opens, draws, resizes, closes, titles and points without a line changed in either. About 150 lines: agreed (a guess, as 01's).
2. "Only a relink" holds for the code, not for the build. The library is linked in statically and both recipes unpack, compile and link in one go and keep no objects. Changing `Dollyfile-x11-window` rebuilds eight recipes that name it: blender, godot, godot-editor, photocraft, zenity, gridcraft, deckcraft, wordcraft. Blender: hours (its task; I have no measured number). Godot's editor: 26 min once (`demos/godot/README.md`); the player: not measured by me. A new package beside `x11-window` spares the five others.
3. Clipboard breaks partly: both drivers take clipboard@0 themselves, not `x11_window_clipboard_*`. Leases stack by descent (`host/clipboard/kernel.c`): the first program under cher takes it from cher, a second one beside it gets EBUSY and copies only within itself. Mend: some ten lines in each driver, `tina_clip_read/write`. In the same build.
4. Fingers: Godot reads touch@0 only on the page, not on the window way, so in a window it gets the first finger as a mouse. More fingers need a new record in the interface (`tina_window_read_contacts`) and lines in Godot's driver. Blender knows one finger anywhere; the bench's two come from its own helper, touch-fingers, which reads touch@0 and would not see cher's window.
5. Pointer lock: Godot calls `x11_window_set_pointer_relative`; the shim answers with the cursor `captured`, MOTION and CAPTURE. Fits on paper. It then has to remember the cursor shape and put it back. Blender's driver has no lock or warp, on X or here: dragging a number stops at the edge.
6. Second windows: none. Blender's driver opens one and stacks further ones (Preferences, renders) over it at full size; Godot's has only its main window. As today.
7. Size after fast drags is the likeliest fault. tina's frame file has one size, and a frame read back from the card can arrive at the old one: the shim must drop it or resize first, under a lock, since Godot may present from another thread than it reads records on (guess; to check). The last size must be sent even if no record follows. Test: twenty fast drags, as for the bell.
8. Also: `x11_window_present` takes blue-first pixels, tina red-first, so a swizzle a frame; and nothing paces the frames, so the shim should wait for cher's showing or Godot draws and reads back more than is seen.
9. Speed decides whether it is worth it: read-back and upload stay. Measure Blender and Godot in an X window at 1600x900 first (no build). If that is too slow to work in, wait for the shared surface of `host/gpu/client.c`.
10. My order: the shim as its own package, tried first with a small program over `dolly_gpu_window_frame` (minutes); then Godot, clipboard and fingers included; then Blender once, together with `next/blender-size`, the dark start and the kept shaders. Not for the bell: it runs one program at a time over the whole page and gains nothing from windows.

**Order, decided 25 December** (coordinator, on 01's design and 06's judgement): 1. Blender and Godot's editor in an X window inside cher, measured against the whole page, no build. 2. The second implementation of `x11-window.h` over cher's windows as a package of its own (changing x11-window itself would rebuild eight recipes), tried with a small program, with the clipboard and the size after fast drags. 3. Godot built on it (its editor took 26 minutes once). 4. Blender once, with its other waiting changes: the last size after fast drags, the dark start, the shaders kept in the image.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
