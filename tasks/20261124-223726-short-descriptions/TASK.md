# Image descriptions fit one line of the menu: at most 79 characters

- STATUS: OPEN
- PRIORITY: 90
- TAGS: site,docs,owner,0.1.9

Feedback on slopshare.dev: "Suggestion: remove `.description { overflow: hidden; }`". The image menu
(`index.html`, `menu.html`; rows from `scripts/image-menu.mjs`) keeps every cell on one line
(`white-space: nowrap`, `table-layout: fixed`) and ends a description that does not fit with "…".
The owner (2026-11-25): "make it a task to make the descriptions shorter. I don't want them to
extend to multiple lines, and current ones get hidden on most displays."

Measured on the live menu (v0.1.8, 265 descriptions): median 96 characters, 90th percentile 194,
longest 614. The description column holds 110 characters from a 1280-pixel-wide window up
(`main` is at most 76rem; the name and links columns take 25rem; 0.9rem Iosevka Term at 0.5em a
character) and 79 at 1024 pixels. 108 descriptions are cut at 1280 pixels and wider, 177 at 1024.

Each description is one `- `IMAGE`: description` item in the README beside the recipe
(`scripts/image-menu.mjs`); `amy list` prints the same words for a package.

## Done when

Every image's description is at most 79 characters, so the whole of it shows from a 1024-pixel-wide
window up. `scripts/image-menu.mjs` refuses a longer one, naming the README, so the source suite
keeps it so. The longer words move into the README's prose where they are worth keeping. The
menu's CSS is unchanged.
