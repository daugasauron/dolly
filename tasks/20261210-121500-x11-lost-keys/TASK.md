# X desktop: the first key after a click that moves focus is lost, and keys typed while Ghostty starts

- STATUS: CLOSED
- PRIORITY: 260
- TAGS: bug,x11,desktop,input

## State (15 December 2026)

Found and fixed on `fix/x11-lost-keys` (lane B): the X server holds the keyboard with the pointer
while a window manager's click to focus waits.
- The new test `demos/desktop/test/desktop-focus-keys-browser.mjs` passed 10 of 10 alone per
  browser, 23:03-23:20 on 14 December (`work/evidence-2026-12-15/window-system/ten.log`, `ten/`).
- Built in lane B's tree from round 11n's images on :154.
- The fix rebuilds xorg-server and desktop, which are demo images. Office and classroom pin an
  older xorg-server recipe.
- To close once the round has run it.

## Found (lane B, 15 December 2026)

Reproduced without a model (`work/evidence-2026-12-15/window-system/lost-keys.mjs`):
- two Ghostty windows; a click into one, then a command typed with no pause; then into the other;
  10 times each;
- on main's server: 1 of 20 commands lost its first key in Chrome, 8 of 20 in Firefox;
- each lost key went to the window before: it waited on that window's command line and came out at
  the start of its next command ("eecho a5"), or at its prompt at the end.

The cause is IceWM's click to focus (`wmcontainer.cc`):
- `XGrabButton(…, GrabModeSync, GrabModeAsync, …)`: the pointer is frozen from the press until
  IceWM's `XAllowEvents`, the keyboard is not;
- IceWM sets the focus before `XAllowEvents`, but the server processes the keys that follow the
  press before IceWM, a Wasm process of its own, has answered;
- so they go to the old focus. Linux's X has the same race, lost only to a WM that answers in
  under a millisecond, before a person's next key.

The fix, in `demos/x11/xorg-server-dolly.patch` (`dix/events.c`, `ActivatePointerGrab`):
- a passive grab that freezes the pointer also freezes the keyboard
  (`CheckGrabForSyncs(…, GrabModeSync)`);
- the server queues the keys and replays them in order when the client lets the pointer go
  (`ReplayPointer`), which IceWM does after setting the focus;
- with the fix: 20 of 20 commands whole in each browser, with no pause after the click.

Keys typed while Ghostty starts (`x-desktop.mjs`, k1: typed at once after Ctrl+Alt+Enter) go to the
window focused then, as on Linux. Here that was the desktop's, which ignores them. IceWM focuses
Ghostty's window when it maps, seconds later in Dolly. Nothing is changed there: where Linux's X
sends them is the bar.

The window system (`tasks/20261210-112750-window-system`) cannot have this fault between its
windows: one process, the manager, orders a press, the focus change and the keys after it.

## Seen

- **A Pi image on the X desktop** (10 December): on the X desktop, the first keystroke after a
  click that moves focus to Pi's Ghostty window is lost. So are keys typed while Ghostty starts.
  The live request reached the model as "raw a small apartment" ("d" lost). The tests of that
  image waited before typing, which hid it.
- **Possibly related,** desktop-opens-ladybird (lane B, 10 December): Pi's `xdotool` command typed
  into Ghostty arrived as "clickkkk" once, in Chromium under load (a key release late, then X's
  autorepeat?). Not reproduced in 10 of 10 runs afterwards.
- **A lead for "clickkkk"** (lane B, x-text-input, 11 December, read, not tested): XKB's
  RepeatKeys is on by default (xorg-server's xkb/xkbInit.c:500), so the server repeats a held key
  itself after 660 ms, whatever presses arrive; Xsdl forwards the browser's repeats as well. An
  xdotool release processed late under load would repeat the key so.
- **The owner's rule** (memory, native terminal keys): keys to a focused terminal act as natively.
  A lost first key breaks that.

## Work

1. Reproduce without a model: click from one X window into a Ghostty window and type at once,
   with timing. Also type while Ghostty starts. In both browsers, on :151 under its lock.
2. Follow one key through the path:
   - the page's input@0 record;
   - the X server's input (its Dolly driver);
   - IceWM's focus change, and the client's FocusIn ordering;
   - Ghostty's key handling.
   Find where the key goes: delivered to the previous focus? Dropped before the client maps or has
   focus? Whatever Linux does in each case is the bar.
3. Fix the cause where it lies, without a test-side wait. If the fix reaches the core (input@0,
   the X server's driver), write an impact note first and batch it (AGENTS.md, "Changing the
   core").
4. A browser test that clicks into a window and types immediately, and fails on a lost key: 10 of
   10 alone per browser.

## Done when

- No key is lost after a focus-changing click, or while a terminal starts. Keys typed before a
  window can take them either reach it or go where Linux's X would send them, never nowhere.
- The test passes 10 of 10 alone per browser.

## Closed (18 December 2026, 18:59)

Not done: the X desktop is not the owner's environment (no X: aretha and cher).
