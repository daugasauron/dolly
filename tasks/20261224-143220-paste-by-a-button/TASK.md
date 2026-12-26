# On a PC, a program's own "Paste" button gets nothing

- STATUS: CLOSED
- PRIORITY: 60
- TAGS: clipboard,input,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** Two demos live on what the person brings along: a crossword out of any text (`demos/cross`) and a formula for any numbers (`demos/formula`), both on `swarm/tool-cross-2`. Each draws a button, "Paste your text" and "Paste numbers". On a PC a press on it finds Dolly's clipboard empty, however much the person has just copied. So the button only says "press Control V here".

**Measured** (24 December, Chrome on this PC, `/crossword/`)
- Page 1920x1080: text copied outside, then the button: `tina_clip_read` gives nothing.
- The same text, then Control V: the program reads all of it, and has a crossword after 2.5 s.
- Emulated phone (390x844 and 844x390, touch, clipboard allowed beforehand): after the first touch the page shows "keys", "Paste" and "Keyboard" below the picture. Its Paste brings the text, and the crossword is made of it. **The phone's case works.** An earlier version of this page said the opposite; that was read from the code, not tried, and wrong for programs under cher.
- Not tried: a real phone, Safari, Firefox, and the question the browser asks when nothing is allowed yet.

**Where.** Dolly's clipboard is filled only by the browser's own `paste` event (`host/input/input.mjs`, line 810) and by the page's Paste button (line 845). That button shows only on a phone, and only beside buttons shown through `touch@0` (`paste = programButtons > 0 && phone`, line 873). cher shows one, "keys", so all its programs get Paste. By the same line a program that takes the page without cher and shows no buttons gets none on a phone; that is read, not tried. `clipboard@0` writes and "reads nothing" (`docs/browser-boundary.md`), on purpose. No task covers it: `20261224-021914-two-clipboards` is about two ways to the same text inside Dolly.

**What the browser asks for** (from the Clipboard API, not tried one by one)
- `navigator.clipboard.readText()` within moments of a press or key, in a page with the focus. Chrome asks once for the site; Safari and Firefox show a small "Paste" of their own at every read.
- Or a `paste` event (Control V), which needs no leave.

**What could be done**
1. Nothing in Dolly. The program says "press Control V here" on a PC and "press Paste below" on a phone. That is what both demos do now. Recommended.
2. The program says it can take text (a flag beside its lease), and only then does the page show its Paste button on a PC too. The person still presses the page's own button. A word more in the contract, for when a program is met for which Control V isn't enough.
3. A record "paste, please" after a press, upon which the page reads the clipboard. The program isn't trusted: it could ask after any press, and where Chrome was once allowed, nobody would see it. Not recommended.

**How to know it's done.** For the second: copy a page of text, open such a program on a PC, press the page's Paste: the program has the text. A program without the flag shows no button.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
