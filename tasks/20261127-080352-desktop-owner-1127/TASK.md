# The owner's notes on the desktop of round 019g (27 November)

- STATUS: CLOSED
- PRIORITY: 255
- TAGS: bug,desktop,x11,owner,0.1.9

The owner (2026-11-27, about 08:00), on the desktop served on 9069 (round 019g3's catalog): "Small
nitpicks. Ladybird window starts in a weird position for me. Can move it so it's fine. airtime game
doesn't work at all, it never takes the mouse on click. xonotic and 0ad seem awesome! voxel flyovers
window is too large at startup, so can't resize it even. Same with photocraft. Also.. when I use pi
inside the desktop it says "dolly does not support detached processes" so almost nothing works."

- **Pi:** the tile installed `pi`, upstream Pi, whose bash tool spawns its shell detached, which
  Janis refuses (`demos/javascript/janis.js`, `childOptions`). `pi-dolly` brings Dolly's extension
  (`demos/pi/dolly-tools.js`: the shell tool runs Slop). The tile installs `pi-dolly` (branch
  fix/desktop-owner-1127 `64d6be759`).
- **Voxel Flyover and PhotoCraft too large:** IceWM limits a new window to the work area
  (LimitSize), not a client's own later resize; Voxel Flyover's project asks for 1920x1080. IceWM's
  patch now holds a client's resize within the work area, its borders in reach (`64d6be759`).
- **Ladybird's start position:** Qt asks for the top left corner, under the taskbar; IceWM's window
  options give Ladybird 1280x780 at +160+60 (`64d6be759`).
- **Airtime never takes the mouse:** Godot draws into X through Dolly's x11-window, which has no
  pointer capture (no grab, no relative motion), so no Godot game can capture the mouse on the
  desktop. Needs a capture in x11-window (a grab confined to the window, which Xsdl's game rule and
  the page's lock then follow) and Godot's display server using it; that rebuilds Godot, its editor
  and the games, Blender and PhotoCraft (x11-window is static), so it goes with a later round.
- Xonotic and 0 A.D.: "awesome".

## Done when

Each of the four in the owner's steps on the desktop, in Chromium and Firefox: Pi's tile runs a
command through its shell tool; Voxel Flyover and PhotoCraft open within the screen and resize by
their borders; Ladybird opens below the taskbar; Airtime takes the mouse on a click and turns with it.

## Progress (27 November, 11:00)

- Pi: the tile's pi-dolly passes the desktop packages test in Chromium and Firefox (its first screen
  in Dolly's theme, its window closed), round tree `ef4b3042d`.
- Ladybird: opens at 160,60 1280x780 below the taskbar, now in IceWM's frame
  (`ui.window.use_server_side_decorations`, task ladybird-resize-cursor); the desktop test passes
  in both browsers.
- Voxel Flyover and PhotoCraft: with IceWM's limit the frame fits the screen, but x11-window's
  user position (centred on the screen: 0,0 for 1920x1080) put its title bar under the taskbar
  (probe in Chromium and Firefox). x11-window now centres in `_NET_WORKAREA`
  (feature/x11-capture `2056db752`); building in work/capture with Airtime's capture.
- Airtime: x11-window's relative pointer (feature/x11-capture `fac380e90`, Xsdl's
  `_DOLLY_POINTER_CAPTURE`) and its desktop test (`f5ad30621`); building in work/capture.

## Airtime's capture and the windows' size, measured (27 November, 12:15)

In work/capture (feature/x11-capture with fix/desktop-owner-1127), on Xvfb :155 and :157:

- Airtime (`desktop-airtime-browser`): a click in its world takes the page's pointer, a 40-pixel move
  turns the view (23 pixels in Firefox), it stops with the mouse, Escape gives the pointer back, its
  title bar's close button closes it. The capture had waited for the next input record (Dolly's SDL
  driver cannot be woken); Xsdl's input thread now waits 50 ms at most (`e1682c130`). Since then the
  first click took the pointer in Firefox 4 runs of 4 and Chromium 9 of 12 (a second click took it
  where tried), under the round's load. Xsdl's log of a miss: the click came before Godot asked for
  the grab (Airtime still loading 5 s after its window opened), and a deferred grab waits for the
  next press. The test now clicks once Airtime's scene is drawn, as a player does once the game asks
  (`27414d003`): 4 runs in each browser took the pointer at the first click.
- Voxel Flyover: with x11-window centring in `_NET_WORKAREA` (`2056db752`) its window starts below the
  taskbar, its title bar shown; IceWM's map-time limit now keeps its borders on the screen too
  (`fdd0af8b7`), and a drag of its corner resized it in Chromium (0,25-1599,899 to 1400,700).
- Donna (`desktop-donna-browser`): passes in both browsers through its first screen (Enter, the
  command line), in IceWM's frame.

## State on main (27 November, 18:30)

Round 019h merged (`9325cc926`), served on 9069 (work/desktop-serve6). Done in both browsers: Pi's
tile runs commands (desktop packages test), Ladybird below the taskbar in IceWM's frame (desktop
test), Airtime takes the pointer at a click and turns with it (desktop-airtime, the round's GPU stage).
Voxel Flyover and PhotoCraft open within the screen, their title bar (Voxel Flyover's IceWM's,
PhotoCraft's its own) below the taskbar and their borders on it. Left: resizing by the border. A
drag of Voxel Flyover's right border (x 1599) narrows it to x 1400 in Chromium; in Firefox the same
drag at the canvas's last column does nothing. A drag of PhotoCraft's right border (x 1521) in
Chromium leaves it as it was and takes its focus away (its border turns grey).

## Closed (27 November)

On main with round 019h (`9325cc926`), in Chromium and Firefox: Pi's tile runs commands, Ladybird opens
below the taskbar in IceWM's frame, Airtime takes the pointer at a click and turns with it (the round's
GPU stage), and Voxel Flyover and PhotoCraft open within the screen with their borders on it; Voxel
Flyover's border resizes it in Chromium. PhotoCraft's frame and border resize, and the drag at the
canvas's edge in Firefox, moved to `20261127-183500-photocraft-desktop-frame`.
