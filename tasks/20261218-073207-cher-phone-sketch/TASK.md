# A sketch of cher for a smartphone: the same commands, the shortcut panel made for touch and swipes

- STATUS: CLOSED
- PRIORITY: 700
- TAGS: cher,phone,touch,design,owner

## The owner, 18 December 2026, about 07:30

"Separately, and this is the reason why I want each action in the "cher OS" to have a shortcut, I
want to scetch implementing the same cher system, but tailored for a smartphone, where the shortcut
menu is like swipe/touch friendly etc, add a sepatare tatr task to start on a sketch of this."

(From tasks/20261218-073206-cher-morning-feedback.)

## Starting points

- Every command of cher is a key in `~/.config/cher/keys` (tasks/20261217-211120-cher-keys-bar): the
  same table can be the phone's, its groups the panel's pages.
- `demos/cher/phone-shell.mojo` is a phone's window manager over aretha@0 today (one window shown at
  a time, a home of tiles); touch@0 gives the page's touches.

## The sketch (09:05)

cher itself on a phone, not a second manager: the same keys file, the same actions (act), the same
panel's entries (bindings), and fingers as one more way to type them.
- The leader for fingers: a swipe up from the bottom edge, or the page's keys button (input@0's
  bar shows a program's buttons always, so cher registers it once a finger has touched: a desktop's
  page keeps no bar).
- The panel as tiles: a band at the bottom (thumbs), tiles at least 200 CSS pixels wide and three
  lines tall (the page's scale), each its key in the accent and what it does; a range a tile per key
  (workspace 1 to 9); `A/B` taps A.
- A tap on a tile types its key (bindings.typed_chord, a key's path too); a group opens its page; a
  staying group (cher's) stays for the next move; a swipe to the right is the back key; a tap beside
  the tiles ends it; any other finger is the pointer, as phone-shell's.

Built on feature/cher-morning (2f590e085): demos/cher/test/cher-touch-browser.mjs (Pixel 7) passes in
Chrome and Firefox. Next for the sketch: windows full by default on a phone (a window is a screen
there), the bar's workspaces as touch targets, a long press as the leader, and the owner's look.

## Windows full on a phone (18 December, 21:25)

feature/cher-phone-full (be971a325, work/cher-phone), unbuilt until tonight's core round ends: on a
screen narrower than 700 CSS pixels (the page's scale known) each window is the whole screen from its
opening, the bar and popups aside; `align` and `fullscreen` still frame it. cher-touch-browser.mjs
first checks that window one (120 by 80) fills the Pixel 7's screen as it opens. Left for the
sketch: the bar's workspaces as finger targets (bar.c: a finger's press, contact above 0, takes the
nearest workspace within 24 CSS pixels; needs the bar in the touch test), a long press as the leader
(over the bar or the desktop only: a window's press goes to it at once, for latency), and the owner's look.

## The bar for fingers (21:57)

On feature/cher-phone-full (2d941007c), unbuilt: bar.c takes the scale from RESIZE, and a finger's
press (contact above 0) chooses the nearest workspace within 24 CSS pixels, a mouse's only the one
under it. cher-touch-browser.mjs runs the bar and taps beside 2 (window two shown), then left of 1.
The long press (22:02, 8f0dd3b6e, unbuilt): cher holds a finger down on the bar (its press not
forwarded) until it lifts, a tap the bar then gets, or 500 ms pass, the leader's panel, its lift
ignored; the loop wakes for it. Windows' presses still go at once. cher-touch-browser.mjs holds a
finger on the bar's right and counts the leader's four tiles. To compile and run after the round.

## First run (19 December, 10:56)

Built on round 19's images with feature/cher-newest-pace (test/cher-after-19, night-1201):
cher-touch-browser.mjs fails at its first check, window one not the whole screen (cher's desktop at
x 4). cher knows a narrow screen only from the scale in a RESIZE, and input@0 sent SURFACE only when
the page resized the canvas while the lease was held: a phone's page that never resizes after cher
takes the lease gives no scale, so `narrow()` stays false. The scale reaches the kernel's terminal
driver (display@0's mailbox) but no program. A contract gap, not cher's: fix/input-surface-at-lease
(7a476d0b2, work/input-surface): the page sends the surface as a program takes the lease
(host/input/input.mjs; input.h's comment, a seed header, so it goes with batch/20), and
pointer-browser.mjs reads the size with no change of the page. Next: that and cher-touch on it, once
cher's 10x lanes end (no change of the page under them); the branch merges after batch/20's round.

## With the surface at the lease (19 December, 12:30)

On round 19's images with fix/input-surface-at-lease's page (night-1201): cher-touch-browser.mjs 10 of
10 in both browsers (build/10x-cher-2): window one the whole screen from its opening, the bar's
workspaces by fingers, the long press's leader. Firefox needed the first finger closer to 2
(18e3b2721: the page's keys button, brought by that finger, moves the frame before it lifts; x 60
was 22 pixels from 2's edge, Firefox's reach at scale 1 is 24). pointer-browser.mjs with its new run
(no change of the page: the program reads the canvas's size at the lease) 10 of 10 in both, and fails
without the fix (SURFACE 0 0). Both branches are in batch/20 (e78644765), whose round closes this.

## In the batch's round (19 December, 20:28)

On round/20's images cher-touch failed its first check again, the surface at the lease in place:
cher made a window the screen only when it opened after cher knew the scale, and the test starts
cher, its bar and window one together; a window that opened before cher read input@0's first
SURFACE stayed at its size (round 19's images happened to order them the other way). A phone's
session has the same race, so the fix is cher's (22fe45797): a screen that becomes narrow (its
scale known after windows opened, or turned narrow) makes each window the screen. With it, the
cher tests also install display's and input's clients (terminal-at-open took them out of system).
Next: round/20's images again for cher, then cher's tests 10x.

## Closed (21 December 2026, 13:35)

The sketch is in main (feature/cher-phone-full, with cher's narrow-screen fix 22fe45797), and its
tests pass in 0.1.11's release round (round 21e on 1dc5e597f): cher-touch-browser.mjs and
phone-shell-browser.mjs among cher's nine, all exit 0. The 0.1.11 candidate the owner tries on the
iPhone (https://192.168.1.157:9443/v0.1.11/) carries it; what the owner says of it on the phone
opens the next step as its own task.
