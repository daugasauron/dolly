# A phone has no way to save the session (page side of snapshot@0)

- STATUS: OPEN
- PRIORITY: 110
- TAGS: phone,snapshot

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

25 December 2026, dh, from cher's finder.

- **What:** the only way to save is Ctrl+Shift+S (`host/snapshot/ui.mjs`, `claimsKey`). A phone's keyboard has no Ctrl. The buttons under the frame are
  Keyboard, Paste and those that a program asks for with touch@0 (`keys`).
- **Who meets it:** anybody who installs a program in cher with a finger and reloads: all of it is gone. enya says so on a phone, and can name no way out.
- **What would help:** a button `Save` in that row where the image has snapshot@0 and a finger has touched; it opens the same dialog. The page's own action, as the
  key is: nothing in Wasm asks for it.
- **Not tried:** the dialog on a phone's screen with its keyboard up.
