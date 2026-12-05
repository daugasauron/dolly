# The Craft apps open in their dark theme

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: ui,craft,0.1.10

The owner, 5 December 2026: "I want all these apps to use dark theme by default."

GridCraft, WordCraft, DeckCraft and PhotoCraft follow the system's appearance (WordCraft:
`crates/ui-egui/src/theme.rs`, `Appearance::System`; GridCraft's `system_theme` tests). Dolly's winit
platform answers `Window::theme()` with `None` (`demos/craft/platform/winit/window.rs`), so they open
light. One answer in the shared platform turns them all dark: `Some(Theme::Dark)` (and the theme
event at start), which Dolly's terminal palette matches. An app whose own setting says light
keeps it.

Done when each Craft app opens dark on a fresh image, on its page and on the desktop, with its
browser test checking the first frame is the dark theme's.

## Closed (2026-12-05, `fix/craft-dark`)

Dolly's winit platform reports the system's appearance as dark (`282583445`):
`ActiveEventLoop::system_theme`, which eframe reads as it builds its egui-winit state (egui's
`system_theme`, which WordCraft's `Appearance::System` and GridCraft follow), and `Window::theme`.
No theme event is needed. DeckCraft does not follow the system: its own setting (`ui.json`'s
`brightness`) is light unless set, and its first frame stayed light (ribbon 1% dark, on the page
and on the desktop). Its package writes that setting dark, a file as a user would write it, which
the user's choice replaces (`0c959bcf9`). Nothing in the apps changed.

Built here: zenity, GridCraft, WordCraft, DeckCraft and their routes (`69e7a277f`, `326bfcad8`,
`0c959bcf9`). PhotoCraft was not built or checked here: its pins follow the platform's, round 7
builds it, and whether it follows the system's appearance is not measured.

The page tests check the first frames, half a second after the first, with `shownShades`
(`test/browser.mjs`): the ribbon over half dark and under a fifth light, and a box white in
either theme (empty cells, the page's margin, the slide) white. The check's negative: these
apps' light frames of before the change measure their ribbon 1% dark and 93-96% light. In Chrome
and Firefox, `gridcraft-gpu-browser.mjs` (ribbon 96% dark), `wordcraft-gpu-browser.mjs` (87%)
and `deckcraft-gpu-browser.mjs` (94%) passed (`00150dbce`, `9ce730530`;
`build/clipboard-evidence/{gridcraft,wordcraft,deckcraft}-dark-{chromium,firefox}.log`). On the
desktop, opened from Ghostty in X windows (Chrome): GridCraft's ribbon 94% dark, WordCraft's
88%, DeckCraft's 93% (`build/desktop-evidence/chromium-*-dark.png`).
