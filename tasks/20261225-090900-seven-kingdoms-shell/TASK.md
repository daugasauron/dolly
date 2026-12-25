# Seven Kingdoms draws its menu, then the shell beside it answers nothing

- STATUS: OPEN
- PRIORITY: 40
- TAGS: demos,sdl,display,0.1.12

**Cause, found 25 December: the test types where nobody reads.** It is no hang, neither of the kernel nor of the game. While the game has the page it holds the keys
(`__dolly.inputTransport.leased()` is true), so the `kill $game` the test types goes to the game. `visibleTerminalText` fails for the same reason: the terminal
isn't on the page then. A person sees nothing wrong: the game takes the keys, and its menu has Quit.

Shown with a job of the shell's beside the game, one run in Chrome on tree-fewer's `default` (e9752b6bf): while the menu stood it wrote the time each second
and listed the processes, all alive; a typed `echo TYPED > /tmp/typed` made no file; the job's own `kill` returned 0 and ended the game at once, and the
shell answered again. In Firefox the typed silence was seen too, the job's `kill` was not tried there.

**Condition for the next release:** its test is green, or the game leaves the site by name (`config/domain-pages-images.txt`, with an exception by name in
`test/dollyfile-graph.test.mjs`, which holds that the site publishes every package). A program whose shell stops answering isn't published as working.
It is not in the unlock round (25 December 2026); the lists stand as they are, since that round publishes no site.

`demos/rts/test/amy-browser.mjs` starts the game in the background of a default session, sees the menu and ends the game with
`kill $game`. It hangs there. `probe.mjs` (here), 25 December, one run in Chrome, the image built by tree-fewer (e9752b6bf):

- 3 s after its start the game's 800 by 600 picture is there, 168 colours, and stays.
- A command typed then (`cat /proc/processes`) has no answer in 60 s, nor have `kill` and `kill -9` of the game in 20 s each. The page's
  own reading of the terminal fails too: "timed out waiting for terminal selection publication".

## To do

`demos/rts/test/amy-browser.mjs` ends the game by its menu's Quit, as a person does (branch `round/seven-kingdoms-test`). To run ten times in each
browser, alone, on the round's own images once they stand.
Passed once in Chrome and once in Firefox on the images of e9752b6bf (tree-fewer), 25 December 12:51.

Done when the test passes in both browsers ten times, or the game is off the site by name.
