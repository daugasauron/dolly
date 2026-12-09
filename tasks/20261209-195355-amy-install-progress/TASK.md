# amy on the desktop shows an install's progress: bytes so far of the whole

- STATUS: OPEN
- PRIORITY: 275
- TAGS: amy,desktop,packages,0.1.11

## State (9 December 2026)

Open. The owner, 9 December: "In amy on the desktop I want to add a loading indicator, something
like X/500mb that updates is fine. Just something that indicates progress when installing."

Now amy-gui (demos/desktop/amy-gui/amy-gui.zig) runs `amy install NAME` and marks the tile busy
until it ends; amy (programs/commands/amy.c) has each pack fetched by packages@0
(`dolly_packages_fetch`), which returns when the whole pack is in. Nothing reports bytes on the
way, so a large package (a model, LLVM) looks stuck for minutes.

To decide: where the count comes from (packages@0 reporting bytes received while it fetches, or
amy fetching in parts), the least contract that gives it, and how `amy install` prints it in the
terminal (one line that updates) so amy-gui shows the same text.

## Done when

- `amy install` of a large package shows bytes received of the total, updating while it downloads,
  in the terminal and on its tile in amy-gui; small packages are not slowed down.
- packages@0's change, if any, is in its WAT, docs/browser-boundary.md and its tests.
- A browser test installs a package over a slowed connection and sees the count rise to the total.
