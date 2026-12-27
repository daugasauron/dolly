# The phone shell measures its gestures in raw pixels, so on a phone's screen its bar and edges are a third of the size meant

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,bug,cher,phone,input,parked

## State
Found by reading, 24 December 2026, at main f238e231c (code as 069e5a4c0; the same on round/0.1.12). Nothing is changed.

**Seen**, 24 December, natively (`work/swarm/audit/scratch-A5/show/phone.sh`): a finger goes down 40 CSS pixels above the bottom, inside a bar of 48, and swipes up. At scale 1 the shell takes the swipe; at 2 and 3 the app gets the press. The smaller points were read, not run. 20261223-145500 lists programs that ignore the screen's scale; the phone shell is not among them. The second finger is in 20261224-021913-second-finger-lost-in-windows and not repeated.

## The finding
`demos/cher/shell.mojo:23-25`: `BAR = 48`, `EDGE = 32`, `GAP = 24`; the swipes 80, 60 and 40 (:287, :296, :299); the handle 120 by 6 (:353). The shell knows the scale (:321) and only passes it on to the windows (:136). On a screen of scale 3 the bar
to swipe up from is 16 points high, the edge for Back 11 points wide, and a movement of 13 points up counts as "home". `desk.mojo:278` has `css()` for just this.
`demos/cher/cher.mojo:46-47` (`EDGE`, `SWIPE`, used at :96, :128, :133) has the same fault for the finger gestures of the desktop.

**Smaller, same files:**
- `shell.key` (:316-335) passes on keys and text and drops POINTER and SCROLL: a mouse or a wheel at a phone's or tablet's page does nothing.
- A finger that is down belongs to no window: `pointer` (:238-246) asks `target()` for each record. If the app in front ends or another comes up, the new one gets moves and a release without a press, the old one no release.
- `phone-shell.mojo:83-85` asks for the page's answer whether or not `screen.show` showed anything; `cher.mojo` does so only where it did, and stops while covered. The loop from `changes` to `framed` is the same text in both files
  and they have drifted apart here.

## Ways to reconcile
Recommended: `css()` moves from the desk to where both take it, and all these numbers go through it; the finger keeps the window it went down on. Rebuilds cher alone. The common loop could move into `screen.mojo` with it.

## Done when
`demos/cher/test/phone-desk.mojo` passes with the same finger paths at scale 1 and, three times as long, at scale 3; and a press followed by a change of app gives its release to the first app.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
