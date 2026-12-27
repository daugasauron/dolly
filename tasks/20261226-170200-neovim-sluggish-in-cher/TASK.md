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

## A slowed computer and no graphics card, 26 December, 17:36 (agent 01)

One play each, load about 50, from the key to the first new picture, middle / 95 %, ms. "Slowed": two processors shared with busy loops,
2560x1600, this PC's card (Chrome was only 1.5 to 1.7 times slower in a plain loop, a shell loop in the Firefox play about 3 times).
"No card": Chrome with --disable-gpu, 1280x800, no busy loops; cher then draws on the processor, and no notice was on the picture after 16 s.

| | Firefox, slowed | Chrome, slowed | Chrome, no card |
|---|---|---|---|
| shell, typing | 11 / 15 | 10 / 18 | 14 / 23 |
| Neovim, j | 16 / 23 | 16 / 24 | 21 / 30 |
| Neovim, Ctrl-d | 19 / 26 | 17 / 33 | 15 / 28 |
| Neovim, typing | 24 / 35 | 21 / 29 | 18 / 27 |
| Neovim, one wheel step | 32 / 59 | 33 / 52 | 30 / 49 |

First slow case: a file of 50,966 lines, Chrome slowed. The letter comes after 20 / 29 ms, the last picture of each key only after 149 / 168
(34 / 57 in the file of 2,998 lines); with a letter held, 22 pictures a second. Suspected, not proven: Neovim colours the file again after
each letter. Next: Chrome's software card (cher takes any card the browser offers and does not switch to its own drawing), no card on the
slowed setting, the split of one key.

## Likely cause: a card imitated on the processor, 26 December, 17:40 (agent 01)

Chrome with switches for its software card (SwiftShader; the play did not record the card's name yet), against no card at all, where cher
draws on the processor. 1280x800, all processors, one play each, middle / 95 %:

| | software card | no card |
|---|---|---|
| one wheel step, first picture | 161 / 291 ms | 30 / 49 ms |
| one wheel step, last picture | 286 / 461 ms | 89 / 156 ms |
| j held | 12 pictures a second | 36 |
| a letter held | 19 a second, moving 201 ms after | 43, 17 ms after |

The shell slows too (26 a second against 30), so it is cher's drawing under a stream of pictures. Remedy under test: with a software card
cher draws on the processor (cher-cpu, same build); four paired plays decide. Whether the owner's browser had such a card is not known.

## The pairs, 26 December, 17:50 (agent 01)

Two plays each in turn, Chrome, the card named "google swiftshader" in all four: with j held cher drawn by the software card gives 12 and 13
pictures a second, drawn on the processor 37 and 37; a letter held 18 and 19 against 48 and 44; a wheel step's first picture 103 and 125 ms
against 35 and 35.

Decided: the page does not open cher-cpu for a software card, because by its recipe that image has no snapshot@0, href@0, upload@0 or
download@0. And cher's drawing does not move to the processor while windows that programs draw on the card (Pi GPUI, Padu, the Craft
programs) would stay blank; by the code they would, a play has to show it. So the mend for a software card is not simple and probably goes
to the next version.

No card at all, two busy processors, 2560x1600, two plays: typing 33 / 45 and 31 / 49 ms, a wheel step 79 / 104 and 75 / 94, the shell
24 / 34 and 21 / 36. A browser without WebGPU gets this path, so it may fit the owner's computer better. Where that time goes is measured next.

The very large file: probably Neovim's own colouring. Native Neovim on this PC needs 51 ms a letter in it, 0.5 ms with colours off.

## Where the time goes without a card, 26 December, 17:53 (agent 01)

Chrome, no card, 2560x1600, all processors, one play. Processor time per key, ms; threads overlap, so columns do not add up:

| | shell, a letter | j, no scroll | j that scrolls | a wheel step |
|---|---|---|---|---|
| key to first picture | 21 | 26 | 54 | 57 |
| main Worker (kernel, picture to the page) | 14.5 | 25.7 | 29.0 | 51.7 |
| cher | 3.2 | 6.1 | 11.3 | 23.4 |
| terminal | 0.8 | 1.8 | 10.2 | 24.8 |
| Neovim, both programs | - | 3.2 | 4.3 | 9.0 |

Two causes, by the code and not yet proven by a mend; both in the core, so for the next core round:
1. A scroll writes the moved window again as a file, about 15 MB, and libc writes 16 KB a call: about 930 calls.
2. The page takes every picture whole: 4 million pixels copied for one changed line, about 6 ms a picture.
Written down in work/swarm/needs/01-a-write-goes-in-small-pieces.md. Neovim itself in cher takes 1.2 ms for j and 5.2 for a letter.

State: Neovim is not at fault. With a graphics card nothing to mend; with a software card or none, cher is slow at scrolling, and 0.1.12 does
not change that. Open: which computer and browser the owner had; Pi GPUI on both pages with a software card.

## Correction, 26 December, 17:59: a mend for the software card is possible

Played (agent 01): in /cher-cpu/ with the software card Pi GPUI's window opens and draws; it uses the same Mojo libraries as cher and moves to
the processor with it. So its window does not go blank, as was read from the code above. It was only opened, not used.
The mend would be: with a software card the whole session draws on the processor. Decided against it for this release: it needs a small new
program that asks the card's name, a saved session must not carry the choice to a computer with a real card, and programs that draw with the
card's own triangles would lose their pictures (not looked up which). It rebuilds cher, cher-cpu, the house and probably the landing.
For the next version: work/swarm/needs/01-cher-on-a-software-card.md.

## 26 December, 20:00: cher against the plain terminal (agent 01, busy PC, 1 to 4 plays each; not the final comparison)

Key to picture for a scrolling j, in ms, new cher / plain / 0.1.11's cher: Chrome 1x 12-13 / 15-17 / 25-28; Chrome 2x 12-14 / 26-28 / 56; Firefox 14 /
19-21 / 28-32. So the published cher was about twice as slow as the plain terminal on a dense screen, and the new one is faster than both. A held j
still moves less evenly in the new cher (91 keys: 71-76 moves against 79-88 in Chrome, longest stop 83-117 ms against 67). It may be the virtual
screen, which drops WebGPU pictures. To settle: a quiet half hour after Lean, and the owner's own eyes.
