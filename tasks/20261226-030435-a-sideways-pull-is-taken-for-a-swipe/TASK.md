# On a phone cher takes a program's sideways pull for a swipe

- STATUS: OPEN
- PRIORITY: 130
- TAGS: cher,input,phone

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**What a visitor sees.** On a phone they pull a number, slider or dial sideways, or mark text. The value stands still. The whole desktop slides
under the finger and may end on the next workspace, where they did not want to go.

**Where it happens.** Only when all of this is true: the screen is under 700 CSS pixels wide, a second workspace has a window or a program waiting to
start there, and the finger moves within half a second of going down. A narrow browser window with a mouse does it too. One workspace is safe, which is
why rise was mended by dropping its unused ones.

**Seen and read.** R2 saw it in rise. The rest is read in the source (`next/cher-scroll`, 26 December, 03:04), not played.

**Cause.** `demos/cher/desk.mojo`, `swipes` and `swiped`. `swipes` lets a swipe begin on any window. The press is then held back until the finger has gone
8 CSS pixels (`SLOP`). Mostly sideways, it becomes the swipe and the program never hears of the press. Otherwise the window gets it late. A finger that
rests 500 ms (`LONG_MS`) belongs to the window, which no visitor knows. cher never asks whether the program wanted the pull.

**The house (shakira) is not touched by it.** It is its own window manager, not cher. A press on a window's picture goes to the program at once, and so
does every move after it (`hall.mojo`: `down`, `drag`, `CONTENT`). Only a drag beside the windows turns the room. By the source, two cases differ: a
second finger takes the pull away unless the window is as large as the screen, and the first press on a window that hangs on a wall only fetches it.

**Recommended: a swipe begins only on the bar, or where there is no window.**
1. `swipes`: the last line becomes `return at < 0 or self.windows[at].workspace == 0`. The bar is the window with workspace 0.
2. `cher.mojo`, `touched`: a finger on the bar is kept back there (`finger.held`) and never reaches `swiped`. Once it has gone `SLOP` sideways it must be
   handed on as a swipe, and its lift must be no tap. Resting on the bar still opens the keys, and a tap still taps.
3. A bar at the bottom shares its place with the swipe up for the keys (`EDGE`, 40 pixels). There the first direction decides: up is the keys, sideways
   the workspace.

It also brings every press inside a window to its program at once, where today it waits for 8 pixels, the lift or half a second.

**What it costs.** Nobody changes workspace any more by swiping across a program. The bar's buttons and the keys remain. A program that covers the bar has
only the keys (swipe up from the bottom).

**Why not the others.**
- From the screen's side edge: phone browsers use that same pull for "back", so the visitor could leave the page.
- The program says that it wants the pull: every program would have to be changed, and those that are not stay broken.
- A longer way before it is a swipe: a slider is pulled further than any such limit.

**How to know it is done.** In `demos/cher/test/cher-touch-browser.mjs`, with two workspaces: a quick sideways pull inside a window reaches the program as
press, moves and lift, and the workspace stays. The same pull on the bar goes to the next workspace and back and presses no button, with the bar at the
top and at the bottom. A tap and a long rest on the bar do what they did. The step "a finger that rests, and a quick swipe" expects the old behaviour
and has to change.

For cher's next version, not this one.

**State, 26 December.** Decided: a swipe begins only on the bar, or where there is no window. Written on `next/cher-amy`
(a6e5c8b9c), with two things to add from `scratch-01/env/swipe-rest.patch`; a far lift presses nothing. The native desk
test passes with the patch. No browser has played it yet, and the touch test above is still to be run.

A finger walk of cher at a phone's size found the same fault with a slider, a wide table and a drawing. The bar is then what
a thumb must hit: at 390 wide it is 44 CSS px high (88 px measured at scale 2), at the top. At the bottom it would be easier
to reach.
