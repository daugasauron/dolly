# X desktop: the first key after a click that moves focus is lost, and keys typed while Ghostty starts

- STATUS: OPEN
- PRIORITY: 260
- TAGS: bug,x11,desktop,input

## State (10 December 2026)

Open, not investigated.

## Seen

- **newera-pi** (apartment-planner, 10 December): on the X desktop, the first keystroke after a
  click that moves focus to Pi's Ghostty window is lost. So are keys typed while Ghostty starts.
  The live request reached the model as "raw a small apartment" ("d" lost). The newera tests and
  the live script now wait before typing, which hides it.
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
   10 alone per browser. Then remove the newera tests' waits.

## Done when

- No key is lost after a focus-changing click, or while a terminal starts. Keys typed before a
  window can take them either reach it or go where Linux's X would send them, never nowhere.
- The test passes 10 of 10 alone per browser.
