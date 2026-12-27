# On a phone the graphics card's note lies over the program's own buttons

- STATUS: OPEN
- PRIORITY: 170
- TAGS: phone,gpu,ux

## State

25 December: written on `next/gpu-line` (d801fc986), not merged; it goes after `round/touch-frame`. It also answers
`20261223-153000-no-gpu-note-takes-touches` and, on main, `20261225-095729-gpu-line-over-the-first-panel`.
- A card: the word "GPU" in the top right corner for three seconds, at the page's start and at each program's opening. It takes no touch.
- A software adapter or none: a sentence for ten seconds, with a button of 44 px that puts it away. Touches go through its text.
- Ctrl+Shift+F shows the adapter's name and shader-f16. A phone without a keyboard has no way to them.
- The page and its module's Worker only: no contract, no image, and `docs/browser-boundary.md` stays true.
- `test/gpu-indicator-browser.mjs`: on the old page both of its cases fail; on the new one five passes of all cases are green, Chrome 156
  and Firefox 155. The card's case is green on the real card too (nvidia, 390x844, looked at), `test/indicators-browser.mjs` in Chrome.


Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Demos with buttons for a finger at the lower edge, where a thumb reaches. For its first seconds the page's note, "GPU: ... · no shader-f16", lies over them.

**Seen** (24 December, Chrome's phone emulation, 390x844, scale 3, stills of some thirty demos taken 8 to 12 s after opening). The note takes two thirds of the width at the lower right. It covered the third row of the crossword's keys, "Again" and "Tower" of the stone games, half of the room's second row of buttons and the end of nearly every hint line. Not tried by me: a touch through it. The source means clicks to go through the text (`host/gpu/gpu.mjs`, the comment on the "How to enable" link), and agent 09 read the same.

**Where.** `host/gpu/gpu.mjs` (`#gpu-status`, `page.indicators.corner("bottom-right")`).

**What stands in the way.** The owner wants it seen (`20261001-232300-gpu-visibility`: "everything that uses GPU should be obvious"), and it goes after ten seconds (`20261006-105730-corner-indicators`). So it isn't to be dropped.

**Ways to do it.**
1. On a narrow screen the note stands in the page's own bar, or above the frame, and not over the picture.
2. On a narrow screen it says only "GPU" for a hardware card, and the whole text after a tap; a software card or none keeps the whole text.
3. It leaves at the first touch on the picture.

The second with the third: little code, the card stays named, and no program has to keep a corner free. It's the page's side of a module, so no image is rebuilt.

**How to know it's done.** At 390x844 with touch, a program's button in the lower right corner is readable from its first frame on, and the page still says that a GPU is used.
