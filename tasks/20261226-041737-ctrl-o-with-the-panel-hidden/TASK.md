# Pi GPUI: Ctrl+O with the left panel hidden opens a field nobody sees (26 December, for the next version)

- STATUS: OPEN
- PRIORITY: 60
- TAGS: pi-gpui,workspace

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

Found on the image of f27f42b9b at 844x390. With the left panel closed, Ctrl+O gives the keyboard to the path field, which is drawn only in that panel. What is typed goes there unseen, and Enter makes that folder or says why not. "Add project" on the empty page (no project left) calls the same function. The + itself is in the panel, so it always shows its field.

Mend: `self.show_panel(PanelKind::Sessions, cx);` first in `ask_for_project` (`hub/add_project.rs`), and a step in `pi-gpui-browser.mjs` that closes the panel, presses Ctrl+O and ends with a project. Needs a build of `pi-gpui` (29 minutes).
