Keys typed while a program does not read for a moment are lost after the 127th

- STATUS: OPEN
- PRIORITY: 170
- TAGS: input,npm

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Lack:** keys are lost, letters and Enter alike, when the program in front does not read for a moment and 255 records are waiting (`host/input/input.mjs`, `pushRecord` → `refuse`). A key is two records, down and up: the 128th letter is the first to go.
**Seen:** the second stranger's line of 141 letters, typed by a script at 10 ms a key, lost its 128th and 129th ("points race" became "pointrace") and the Enter, so the next line ran together with it (`stranger-2/desk/lost-keys.png`). The page says only "Input dropped" for a moment.
**Measured** (25 December, Chrome, a sandbox of `init` with Pi in front, PC busy; `scratch-03/pc/log/keys.mjs`, `fast.mjs`):
- 250 letters in 0.2 to 1.4 s, no save: 1 line of 10 broken, 34 records dropped.
- 60, 120 and 250 letters at about 20 ms each, 24 lines, half of them with a save begun just before: 0 broken. Another 20 lines typed as fast as the page took them during a save of 2 to 6 s: 0 broken. So the save alone is not the cause.
- By count, a person at ten keys a second loses keys after 12.8 s without a reader. Not seen here.
**Wanted:** a key that finds the ring full waits on the page, as dictated text already does: in `pushRecord`, `this.writeRecord(record) || this.wait([record])` in place of `|| this.refuse()`. `wait` keeps the order, sends on as the program reads, and refuses and counts past its bound (`pasteCapacity`), so a program that never reads still ends in the message.
**To decide with it:** games. Keys kept for a program that stood still arrive late, all at once; today the loss mark makes it let go of what it holds. If that matters, wait only while no program holds the input lease (the terminal's case, which is this one).
**Test, repeatable, without a browser:** `test/input-ring.test.mjs`, ring of 8 as in "a full ring marks where it lost records": 20 `pushSyntheticKey`, a reader that takes three at a time with `sendWaiting()`: all 20 arrive in order, none counted as dropped. Today 7 arrive.
**Reaches:** the page's side only, no image is rebuilt. The two tests that expect a loss (`input-ring`, `display-browser` with its lease) follow the decision.

**Decided** (coordinator, 25 December): a key waits on the page while no program holds the input lease, the terminal's case. With a lease held (games) it stays as it is: late keys all at once would be worse than the loss mark. Page side only; R3 puts it into `round/next-core` with the browserless test.
