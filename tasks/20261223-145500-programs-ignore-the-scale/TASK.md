# Many programs under cher never read the screen's scale

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: cher,sdl,parked

On a sharp screen (scale 2) these are drawn at half size. Found by reading the sources on `swarm/front-on-0.1.12` (swarm agent 01,
23 December); not run.

- All SDL2 programs, one cause: Dolly's SDL driver drops the scale of cher's RESIZE record. cyndi, the system monitor, ClassiCube, Seven
  Kingdoms, amy's package window, deep hedger, fingers, the RTS viewer, two demos.
- The four Craft programs: their window code always answers scale 1.
- X programs without GTK: xclock, xeyes, `imgui-x11`. GTK ones get a whole-number scale once, from the front page and `cherctl open` only.
- cher's old bar and the phone launcher; `splice` on `swarm/web-sound-editor`.
- ImGui's example is fixed on `swarm/imgui-scale`, its test still to run.

Next: SDL's driver first, on a branch, since one change serves ten programs. It rebuilds every SDL image, so it goes with another batch and
not into 0.1.12. SDL programs that scale a fixed picture themselves (games) must not be scaled twice.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
