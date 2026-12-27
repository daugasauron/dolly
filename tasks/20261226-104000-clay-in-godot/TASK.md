# The creature as one Godot program

- STATUS: OPEN
- PRIORITY: 50
- TAGS: demo

`demos/creature` (its README says how it is made). Steps before: branch `swarm/creature-5`, the same task there, with the clay's own numbers.

## Measured, 26 December 2026, Chrome, RTX 5070, load 22 to 30 of 16 processors, one run each

| | the clay is shown after | the church stands after |
|---|---|---|
| the driver's store empty | 18.5, 23.1, 20.0 s | 6 s more |
| kept | 9.7 to 10.3 s | 6 s more |
| a link with 118 strokes, kept | 16.6 s | the same moment |

- **Stops:** all shaders are made behind the page's cover, in one stop of 8 to 11 s with an empty store. After the clay is shown the longest stop was 0.17 s in these plays;
  most lie at the start and the end of a pull. Before, the clay came after 12 to 15 s with an empty store, and stops up to 2.5 s followed in sight.
- **Plants vanished** because the drawing was judged by stops while the church loaded, and never went up again. `game/pace.gd` judges the middle picture of three seconds, only after the
  mist, never while the creature is shaped; after four things without effect, and before the first plant, it draws everything again and compares. Six plays of six, three in each browser,
  load 23 to 30, ended with everything; in sixteen plays no plant was taken away. About 28 pictures a second in Chrome under this load, which fewer pixels do not change.
- **Longest stop** from the first picture to the walk, those six plays, driver's store kept: Chrome 0.15, 0.19, 0.16 s; Firefox 0.11, 0.11, none above 0.1. One play each before that with an empty
  store: Chrome 0.20 s, Firefox 0.11 s; the clay came after 19.6 and 30.3 s. Once 0.28 s in Chrome at load 33.
- **A moving bar on the page's cover** took the game's pictures from 38 to 60 a second down to 5 to 11 (Chrome; the same page with and without it), and a full link 42 s. The cover counts seconds.
- Leaves and ferns could stand right before the eye while the creature is turned; they shrink there now.

## Checks
- `test/creature-browser.mjs` from source on the image of 11:44: three of three in Chrome and in Firefox; the last version, with the phone's tap, once in each. The church then comes from the test's server and not by `amy`.
- `make`'s packs, `prepare-image-sources.sh` with the network cut off, `lint:dollyfiles`: pass.

## Made files
`start.pck` (19.5 MB) and `church.pck` (114 MB) are packed on Linux by Godot's editor and taken as they are, as the bell's abbey is; the README says from what.
The card's picture is this game's, drawn by Godot for Linux at 1280x800, not taken from a browser; ferns near the camera shrink since then.

## What a visitor fetches
34 MB for the start and 100 MB for the church, reckoned from the packs of the image of 11:44 and from church.pck in gzip; to be checked on the built images. On a phone nothing of it before a tap that
names both. The page reads the images only; `dist/static/creature` serves who builds the recipe.

## Left
- The image and `creature-church` built from this recipe, then the suite test on them: only there does `amy install creature-church` run.
- No real phone.
- Two different cards need not give the same bytes from one list; not tried.
