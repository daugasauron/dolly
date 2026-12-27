**Lack:** the dialog of Ctrl+Shift+S (`host/snapshot/ui.mjs`) says "Keep the program's latest checkpoint, files and agent history in this browser", but not that a key typed into Pi's `/login` is in the save, nor that a save is not encrypted (measured 25 December: 0 mentions of either in the dialog; `init`'s page on next/words asks with both before its own first save).

- STATUS: OPEN
- PRIORITY: 220
- TAGS: page,snapshot,security

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Wanted:** one sentence there: "It holds a key typed into /login too, not encrypted: whoever uses this browser can open it."
**Reaches:** every page with `snapshot@0`; the page's side only, so no image is rebuilt. No workaround outside the core: the shortcut and its dialog are the module's.
