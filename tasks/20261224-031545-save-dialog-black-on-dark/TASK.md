# In a page of one's own the save dialog is black writing on dark grey

- STATUS: OPEN
- PRIORITY: 150
- TAGS: audit,page,npm,ux

## State

Seen 24 December 2026 with docs/embedding.md's own page, 0.1.11 packages, Chrome; picture: work/swarm/audit/scratch-A2/save-dialog.png. The code is the same at main 069e5a4c0 and on round/0.1.12 (edf841846), host/snapshot/ui.mjs:18. Nothing is changed.

## The finding

Ctrl+Shift+S opens "Save session" with black text on #262626: the title, both explanations and the buttons can hardly be read. The one sentence that matters, "Refreshing or closing this tab loses its changes", is among them.

The dialog takes its background from Dolly (`--dolly-ui-background`) and its writing from the page around it (`color: inherit`). Dolly's own pages have light text, so it never showed there. The guide's page sets no colour, so the text is the browser's black. The upload prompt and the build panel do it right, with `color: var(--dolly-ui-color)` (host/upload/transport.mjs:133, host/build/ui.mjs:14).

## Ways to reconcile

1. (Recommended) `color: var(--dolly-ui-color)` in line 18. One word, page side only, rebuilds no image. The font is inherited as well (a serif here); the popups' `--dolly-html-font` would fit.
2. Tell embedders to set a colour. Every one of them would meet it first.

## Done when

The guide's page, unstyled, shows the dialog in the terminal's colours.
