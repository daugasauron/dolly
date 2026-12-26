# No window manager passes on that the page lost the keyboard or that records were lost, so a key stays held in a window

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: audit,cher,aretha,bug,input,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
input@0 tells its holder two things that end a held key or button: FOCUS 0 (the browser's window lost focus, `host/input/input.mjs:483-486`) and
DROPPED (its ring was full). The page sends no release of the held keys itself. Every driver on the page's own lease but wine's and raylib's lets go
on them (SDL, GTK 3 and 4, Qt, Godot, Blender, winit, Slopyard).

aretha@0 promises the same to a window: "DROPPED: records were lost: let go of held keys, buttons and contacts" (`host/aretha/aretha.h:67`,
`docs/display.md:87`), and tina's `Manager.send` says a record that did not fit is one "which the manager says with a DROPPED before the next that
fits" (`demos/tina/tina/windows.mojo:301-303`). No manager does either:
- `Desk.route` (`demos/cher/desk.mojo:998-1055`) has no case for FOCUS or DROPPED; `solo.mojo:66-74` forwards six types and these are not among
  them; `shell.mojo` the same. `git grep DROPPED demos/cher` finds nothing.
- `Manager.deliver` (`windows.mojo:322-326`) throws `send`'s False away.

So: hold W in a game in a cher window, switch to another browser window or program, let go there. The game never hears of the release and walks on.
The same for Ctrl or Alt held through Alt+Tab, for any program. SDL's window half would do the right thing with either record (it hands them to
`DollyDispatch`, `SDL_dollyvideo.c:310`), as GPUI's does.

Among programs that open windows, only SDL and GPUI handle DROPPED; `imgui_impl_whitney.cpp`, Ladybird, `home.c` and the Mojo terminal ignore it.
ImGui and Ladybird would be served by FOCUS 0 alone.

## Ways to reconcile
1. Recommended: the managers pass the page's FOCUS on to the focused window (0, then 1 again), pass DROPPED on to it, and `deliver` remembers a
   window whose record did not fit and sends DROPPED before its next. One place, `Manager` and `Desk.route`, plus a line in solo and shell.
   Rebuilds tina's and cher's images.
2. Or the page releases what is held when it loses focus: page only, mends wine and raylib too, but a lost record stays lost.

## Done when
`cher-desk.mojo` shows FOCUS 0 and DROPPED reaching the focused window, and a full events pipe followed by a DROPPED.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
