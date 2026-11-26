# The owner's notes on the desktop of round 019g (27 November)

- STATUS: OPEN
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
