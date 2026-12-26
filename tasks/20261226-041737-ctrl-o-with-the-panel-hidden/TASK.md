# Pi GPUI: Ctrl+O with the left panel hidden opens a field nobody sees (26 December, for the next version)

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: pi-gpui,workspace,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

Found on the image of f27f42b9b at 844x390. With the left panel closed, Ctrl+O gives the keyboard to the path field, which is drawn only in that panel. What is typed goes there unseen, and Enter makes that folder or says why not. "Add project" on the empty page (no project left) calls the same function. The + itself is in the panel, so it always shows its field.

Mend: `self.show_panel(PanelKind::Sessions, cx);` first in `ask_for_project` (`hub/add_project.rs`), and a step in `pi-gpui-browser.mjs` that closes the panel, presses Ctrl+O and ends with a project. Needs a build of `pi-gpui` (29 minutes).

Written, not built: branch next/pi-gpui-panel, on f27f42b9b. The task is tasks/20261226-041737-ctrl-o-with-the-panel-hidden on main; R3 asks for these two in it as well:

- At 390 wide with the left panel open, Send lies over the controls beside it in the message field (scratch-02/gp/phone.png, first and third picture). With the panel closed it is whole.
- In the workspace the plays by hand reported no frame on the graphics card (`gpu-display` hidden), so they stand for the CPU's path. The card's path is covered by pi-gpui-browser.mjs alone.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
