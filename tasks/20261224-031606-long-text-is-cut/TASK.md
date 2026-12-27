# Text put in at once is cut after about 130 characters

- STATUS: OPEN
- PRIORITY: 200
- TAGS: input,phone,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

**Mended on `round/speed`, 25 December, 06:08** (way 1): the page's Worker keeps typed text that found no room in the ring, and what comes after it
behind it, and sends it on as the program reads; at most as many records as a paste has bytes, gone when the lease changes. 5,000 characters put in
at once and Enter reach a program that holds the lease and stops reading for a second, all 5,001 keys, in Chrome and Firefox
(`test/phone-browser.mjs`, one run each). **Not yet run:** the terminal under cher, which waits for cher's images.

## The finding

**What was to be done, and what stopped it.** `swarm/agents-city` has a terminal in a window under cher. A line of about 400 characters was put in at once (Playwright's `insertText`, which reaches the page as a phone's keyboard does: one
`input` event with the whole text). The shell got the first 130 characters; the rest, and the Enter after it, never came. Nothing in the terminal says so.

**Measured** (24 December, 03:04, Chrome, load about 60, one run of `demos/sweep/test/agent-beside-browser.mjs`, its picture was deleted on 24 December, about 22:47, to free disk; the test makes it again): 130 characters arrived. Firefox and a phone's own dictation
were not tried.

**Where.** `host/input/input.mjs`, `typeText` (from line 764): for a program that holds the input lease (every windowed program) each character is a key pressed and let go, two records, four where it takes Shift. The ring to the program holds
256 records (`host/input/dolly-input-0.wat`), and all are written in one go, before the program can read any. 130 characters with their Shifts fill it. The page counts what it drops and shows "Input dropped: the program is not
reading it", which is not the reason here. For a terminal without a lease the same text is one text record and arrives whole. A paste goes another way (one record for the whole of it), so by reading it is not cut; that was not run yet.

**What it would unlock.** Speaking a paragraph to an agent on a phone, a keyboard's stored phrases, an input method's long sentence, in any window. (Guess: dictation puts in a whole sentence at once.)

**Ways to do it**
1. The page keeps what found no room and sends it on as the program reads, in order, with an upper bound. Page side of one host module; no contract and no image changes.
2. Text of more than a few characters goes as text records, as it does without a lease. Programs that read keys alone (X's server) would have to take text; they do for characters without a key.
3. In a program, today: nothing; the loss is before it. A test puts the text in in pieces of 40 characters.

**How to know it's done.** 5,000 characters put in at once into the terminal under cher, then Enter: `wc -c` counts 5,001 in both browsers, also while the program is held up for a second.

**Also from** 20261224-133124-keys-ring, closed as the same 256 places: keys sent without a pause to a window of cher, load about 30: 160 characters
arrived whole, twice; of 240 the ring refused 166 records and 157 characters arrived, so all of the loss is at the ring, none in cher or the terminal.
What waits on the page needs a bound, since it is on the trusted side.
