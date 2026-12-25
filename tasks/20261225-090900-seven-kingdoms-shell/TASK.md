# Seven Kingdoms draws its menu, then the shell beside it answers nothing

- STATUS: OPEN
- PRIORITY: 40
- TAGS: demos,sdl,display,0.1.12

If this is a hang of the kernel beside a program that draws, it concerns every such program, not this game alone; that isn't known yet.

**Condition for the next release:** its test is green, or the game leaves the site by name (`config/domain-pages-images.txt`, with an exception by name in
`test/dollyfile-graph.test.mjs`, which holds that the site publishes every package). A program whose shell stops answering isn't published as working.
It is not in the unlock round (25 December 2026); the lists stand as they are, since that round publishes no site.

`demos/rts/test/amy-browser.mjs` starts the game in the background of a default session, sees the menu and ends the game with
`kill $game`. It hangs there. `probe.mjs` (here), 25 December, one run in Chrome, the image built by tree-fewer (e9752b6bf):

- 3 s after its start the game's 800 by 600 picture is there, 168 colours, and stays.
- A command typed then (`cat /proc/processes`) has no answer in 60 s, nor have `kill` and `kill -9` of the game in 20 s each. The page's
  own reading of the terminal fails too: "timed out waiting for terminal selection publication".

Not known: whether the game, which holds the display and its input, gets the typed commands instead of the shell, or whether something
hangs. The probe types into the page, so it cannot tell the two apart.

## To do

1. The same with 0.1.11's own image. If it does it too, it is no fault of the unlock round, and that decides how urgent this is.
2. Send `kill` from a second terminal or from the test's own process, not typed into the page: swallowed typing and a hang are then told apart.
3. If it is a hang, find it with a small program that only draws, before looking at the game.

Done when the test passes in both browsers ten times, or the game is off the site by name.
