# In a cher window SDL drops the program's cursor, and in no mode has it a clipboard

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,sdl2,cher,clipboard,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
**Cursor.** `DollyWinShowCursor` returns 0 and does nothing (`demos/sdl2/SDL_dollyvideo.c:587-591`), saying "the pointer's shape and capture are
the manager's". The contract says otherwise: a window writes `cursor WORD` with display@0's names (`docs/display.md:78-80`), whitney's programs do, and
SDL itself writes `cursor captured` a few lines on. So in a window an SDL program's text or resize cursor stays an arrow, and a game that hides the
pointer and draws its own shows two. It reports success. On the page the same driver does all of it (`DollyShowCursor`). Leaving relative
mode also writes `cursor default` whatever the program had set (`:604`).

**Clipboard.** The driver sets no `SetClipboardText`, `GetClipboardText` or `HasClipboardText`, on the page or in a window, so SDL keeps
the text inside the program: Ctrl+C in an SDL program reaches neither the browser nor another program, and SDL_SetClipboardText says 0, done.
cyndi patches round it with 40 lines of its own, on the lease and for the page alone (`demos/cyndi/cyndi-io.c:29-62`, "SDL's driver for the page has
neither"). amy-gui, the system monitor and every other ImGui program on SDL have nothing. raylib is the same and says so
(`demos/slopyard/Dollyfile-raylib`, SetClipboardText "not available").

The clipboard as `/dev/clip` was written down as part of a parked SDL change (task 20261215-135440-minimal-desktop, "SDL's clipboard as
/dev/clip, and a POINTER's contact as SDL's finger") and has no open task. It is not on any branch under swarm/.

## Ways to reconcile
1. Recommended, one change to `SDL_dollyvideo.c`, best with the SDL cut of task 20261224-020035: the window's cursor through
   `tina_window_command`, with the same names the page's half looks up; the three clipboard calls on `tina_clip_read` and `tina_clip_write` in
   both modes; cyndi's own code goes. Rebuilds sdl2 and what links it.

## Done when
In a cher window an ImGui field shows the text cursor, a copy from it is in `/dev/clip`, and `git grep dolly_clipboard demos/cyndi` is empty.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
