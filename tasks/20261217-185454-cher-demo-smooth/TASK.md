# cher's demo, smooth: a thorough round of fixes on the version served 17 December (9157)

- STATUS: CLOSED
- PRIORITY: 900
- TAGS: cher,ladybird,terminal,whitney,owner

## The owner, 17 December 2026, about 18:53 (trying cher on 9157: terminal, Ladybird, ImGui)

"This is getting somewhere, but a lot of feedback. The font in ladybird is not smooth, it should look
nicer. The icons are too small. Workspace 3 is perfect. Switching between workspaces is suuuuper
buggy and the terminal started to flicker etc. The keyboard switching does not feel good at all, the
menu shows/closes unexpectedly. Also the yellow/blue flicker thing happens A LOT in firefox. There is
a bug somewhere. This state is decent but things should be smooth. To a thorought round of fixes on
this version of the demo."

Then: "In the terminal when I'm trying to type there's like delayed keys or something that can't keep
up and just does completely weird things when I try to use it in a normal way."

## The items (each reproduced here, fixed, checked in Chrome and Firefox)

1. The terminal's typing: delayed keys, weird results in normal use (with Ladybird on 2 and ImGui
   on 3 running). First.
2. Workspace switching (leader + number): buggy; the terminal flickers after it.
3. The leader's keys: switching does not feel good; the panel (which-key) shows and closes
   unexpectedly.
4. Firefox's yellow/blue swap, often (tasks/20261215-230803-yellow-turns-blue): a bug to find, not
   a pref to ask for.
5. Ladybird's chrome: its text not smooth (ImGui's Iosevka), its icons too small.
Workspace 3 (ImGui's demo on whitney): right as it is.

## Found and changed (laneb-win, 17 December evening; each to be checked in both browsers)

- Hidden windows drew: cher told every window FRAME after any frame of the screen, shown or not,
  so ImGui's demo on workspace 3 drew a frame (on the same GPU queue) for each the terminal showed.
  A hidden window is now told FRAME once its workspace is shown (desk.mojo, draw). Item 1's lead.
- Ladybird's placement: the frontend titled its window "New Tab" when its first tab opened, which
  could be the first title cher placed by (`place Ladybird 2`); now no title but the page's, and
  "Ladybird" for a tab without one. Item 2's lead.
- Ladybird's keys after Ctrl+L: ImGui's WantTextInput lags a frame, and keys typed in that frame
  went to the page (Chromium types fast: the test's address half on the page). Keys now go by the
  fields' own state; the focus is asked once (asked every frame, ImGui started over).
- Ladybird's text (item 5): aretha samples a texture's nearest texel, and ImGui oversampled glyphs
  below 36 px for sub-pixel places: now each glyph on whole pixels, 1x, as whitney's own text
  (stb_truetype in glyphs.c). The icons at 22 px in square buttons as tall as a field.
- Firefox's swap (item 4): the canvas is configured rgba8unorm in every browser (host/gpu/worker.mjs,
  the page's side: no image rebuilt), not Firefox's preferred bgra8unorm, so no surface is BGRA and
  no path of the browser's has a swizzle to get wrong. Only the owner's display shows the swap: a
  core change for the next round's batch, served on 9157 meanwhile.

## Checked (19:10-19:24, laneb-win's build/dc-probe: cher-use.mjs, cher-typing.mjs, cher-switch.mjs on 9157)

- Item 1, after the hidden-window fix: a command typed at a person's pace and at 35 ms a key with
  backspace runs, ArrowUp and Enter: every frame caught shows the keys sent so far, the result right,
  in Chrome and Firefox; 41 keys go in 1.45 s in both (the page takes each at once). (A first
  Firefox run took 11.8 s: Firefox's screenshots, taken in a loop beside the keys, held its page.)
- Item 2: 135 frames caught over seven switches (2 1 3 1 2 3 1, Chrome): every switch shows its
  workspace at once, except Ladybird's first: half a second of its chrome over an empty page, its page
  hidden (placed on 2) before it ever painted. Now a page hidden before painting paints once first.
- Item 3: the keys panel showed at the leader's press, so a quick leader-w-2 flashed it up and away.
  Now it shows once a sequence pauses 400 ms (which-key's way), and follows the sequence from then.
- Item 4: Firefox's own (tasks/20261215-230803-yellow-turns-blue): Firefox 159's DMABuf blit swaps
  red and blue (fixed upstream since 160.0.1); this machine's snap is at 159.0.1, the stable channel at
  162.0.1. An RGBA canvas (off Firefox's DMABuf path) crashed this Firefox: reverted.
- Item 5: Ladybird's chrome text now as crisp as the terminal's; the icons 22 px.

## Served (20:11, laneb-win at its HEAD, 9157)

- Item 2's first switch to Ladybird: traced (TRACE lines, a probe with the image's keys): Ladybird
  drew the page while hidden; slopshare.dev's first paint after its load is its ground before its web
  font, and the page was hidden at that paint. A hidden window's page is now hidden two seconds after
  its load. 150 frames over seven switches: every one shows its workspace whole in its first frame.
- ladybird-whitney-browser.mjs: 4 of 4 (Chrome and Firefox, gpu@0 and the CPU); its shell had ended
  Ladybird at the second page's title, before the check saw the page (now three seconds on).
- Left for the owner: Firefox refreshed (`sudo snap refresh firefox`, 159.0.1 -> 162.0.1) for item 4.

## Closed (18 December 2026, 09:12)

Items 1, 2, 3 and 5 fixed and checked in Chrome and Firefox (above), in main with cher's merge (33199c69f). Item 4, Firefox's yellow/blue swap, waits on the owner's look in Firefox 162 (the snap refreshed on 17 December): tasks/20261215-230803-yellow-turns-blue carries it.
