# The Craft apps open in their dark theme

- STATUS: OPEN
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
