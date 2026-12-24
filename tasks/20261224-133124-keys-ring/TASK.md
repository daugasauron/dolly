# Keys typed or sent faster than a program reads them are lost at 255 records

- STATUS: CLOSED
- PRIORITY: 190
- TAGS: input,host-modules,unlock

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

The page's input ring holds 256 records, the last kept for a loss mark (`DOLLY_INPUT_EVENT_CAPACITY`,
`host/input/dolly-input-0.wat`). A key is two records, press and release, three or four with Shift. What the
ring has no room for is lost (`refuse()` in `host/input/input.mjs`); the page shows "Input dropped: the
program is not reading it", and the reader gets one DROPPED record.

Counted on 24 December, Chrome 2560x1440, image shakira (window manager and five drawing programs), load about 30,
characters sent by Playwright with no pause, read by `wc -c` in a terminal window:

| characters | presses the page saw | records refused by the ring | characters the program read |
| --- | --- | --- | --- |
| 60, five times | 60 each | 0 | 60 each |
| 100, twice | 100 each | 0 | 100 each |
| 160, twice | 160 each | 0 | 160 each |
| 240, once | 240 | 166 | 157 |

166 records are 83 keys, and 240 - 83 = 157: all of the loss is at the ring, none in the window manager, the
window's events pipe (64 KiB, 512 records) or the pty. The manager's own count was not taken; it follows from these.
Before that, a command of about 170 characters sent the same way lost its end and its Enter (seen in a picture only).

Who meets it: programs that type (tests, an agent driving the page), and a person only where the reader stands
still for the time of some 100 keys. Pasted text takes another way.

Repeat: `scratch-01/room/lost.sh TREE NAME` in `heavy` (script `lost.mjs`), with a tree that holds the image shakira.

Possible: the Worker keeps what the ring refuses, in order, and writes it when there is room, as it does with
pointer motion. A larger ring only moves the limit. The first changes the trusted side: what waits there needs a bound.

Closed 25 December 2026, not done: the same 256 places as 20261224-031606-long-text-is-cut; one mend on the page is for both.
