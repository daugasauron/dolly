# Seven Kingdoms draws its menu, then the shell beside it answers nothing

- STATUS: OPEN
- PRIORITY: 40
- TAGS: demos,sdl,display

Not in the unlock round (25 December 2026) for this: neither list of its waves has it. The pages' list (`config/domain-pages-images.txt`) still
names it, since `test/dollyfile-graph.test.mjs` holds that the site publishes every package; whether it leaves there is open.

`demos/rts/test/amy-browser.mjs` starts the game in the background of a default session, sees the menu and ends the game with
`kill $game`. It hangs there. `probe.mjs` (here), 25 December, one run in Chrome, the image built by tree-fewer (e9752b6bf):

- 3 s after its start the game's 800 by 600 picture is there, 168 colours, and stays.
- A command typed then (`cat /proc/processes`) has no answer in 60 s, nor have `kill` and `kill -9` of the game in 20 s each. The page's
  own reading of the terminal fails too: "timed out waiting for terminal selection publication".

Not known: whether the game, which holds the display and its input, gets the typed commands instead of the shell, so that the test
asks for what cannot be, or whether something hangs. The probe types into the page, so it cannot tell the two apart. Next: end the
game from the page's supervisor or by its own menu, then look whether the shell goes on.

Done when the test passes in both browsers ten times, or the game leaves the pages by a decision.
