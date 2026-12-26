# Neovim in cher felt super sluggish on some computer

- STATUS: OPEN
- PRIORITY: 100
- TAGS: owner,cher,terminal,neovim,smooth

## The owner, 26 December 2026, 17:02

"Also, one question. When I tried neovim in cher on some computer, it felt super sluggish. Is there a problem there? Has that been
fixed? Create a tatr task to follow up on this."

Not known: which computer, browser and version (the public site has 0.1.11), and what was slow: starting, typing, moving or scrolling.

## What is known

- Neovim's speed in cher has never been measured. The only numbers are its fetch: 11 MB, 0.4 to 2.9 s (20261221-184449-site-launches-cher).
- cher's terminal scrolls by pixels since 0.1.11, but Neovim takes the wheel itself and draws its own screen, so that need not help it.
- So: no fix is known, and nothing says that the fault is gone.

## To do

1. Measure on the release's cher, in Chrome and Firefox: from a key to its picture, middle and 95 %, for typing in insert mode, holding j,
   Ctrl-d and the wheel through a large source file with highlighting, and starting. The same keys at the shell's prompt beside it, as the control.
2. The same as on a weak computer: few and slowed processors, a large high-density screen, and a browser without a graphics card.
3. Split a slow key: Neovim itself, its highlighting, its writes to the terminal, the terminal's reading, cher's drawing, the browser.
4. Mend the largest part, measure again, and say in which release it is.

Done when: a key in Neovim shows its picture within two screen frames in the middle on a quiet PC in both browsers, the weak computer's numbers
are written here, and the owner has been told.

## Measured, 26 December, 17:18 (agent 01)

The release's cher on this PC, 1280x800, load about 50, one play a browser, 2,998 lines of Lua with colours. From the key to the first new
picture handed to the graphics card, middle / 95 %, ms:

| | Chrome | Firefox |
|---|---|---|
| shell, typing | 8 / 12 | 8 / 16 |
| Neovim, j | 11 / 15 | 12 / 20 |
| Neovim, Ctrl-d | 10 / 16 | 11 / 19 |
| Neovim, typing | 14 / 18 | 14 / 20 |
| Neovim, one wheel step | 19 / 37 | 16 / 21 |

One wheel step is drawn in about four pictures, the last after 72 / 138 ms in Chrome and 67 / 135 in Firefox. Held keys do not pile up. So on
this PC Neovim is not sluggish, and nothing here explains what the owner felt. Not in these numbers: the time from the card to the screen.
Next: two processors with a high-density screen in both browsers, then Chrome without a graphics card; the owner is asked which computer it was.
