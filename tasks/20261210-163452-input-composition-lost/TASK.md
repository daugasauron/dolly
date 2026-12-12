# Input: composed text and characters beyond a US keyboard lost since phone-controls (round 11b: shell-browser, sdl2-browser)

- STATUS: CLOSED
- PRIORITY: 400
- TAGS: bug,input,regression,0.1.11

## State (11 December 2026, 03:40)

Merged into main as 2d06737bd at 03:40 on 11 December. Round 11c (from f3c447dcd) reruns 11b's
suites and GPU stage with the fix; close the task when they pass. X's text path is task x-text-input.

Done on fix/input-composition (work/laneb-input): 97dc7fa4b the fix and its tests, 79fde2c94,
dade42984 photocraft-touch. Page-side only: `scripts/core-impact.sh main HEAD` prints "Rebuilds:
none". Every test below passed 10 of 10, each run alone, on dade42984 (02:19 to 03:39). Left: the
merge, and on it the docs/display.md line and X's text path in the next round's batch (below).

| test | Chromium | Firefox |
| --- | --- | --- |
| test/shell-browser.mjs | 10/10 | 10/10 |
| demos/sdl2/test/sdl2-browser.mjs | 10/10 | 10/10 |
| test/phone-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-phone-browser.mjs | 10/10 | 10/10 |
| test/touch-browser.mjs | 10/10 | 10/10 |
| demos/photocraft/test/photocraft-touch-browser.mjs (GPU, :154) | 10/10 | (Chrome only) |

Logs: work/evidence-2026-12-10/input-composition/ten/ (TEST-BROWSER-N.log, summary.txt;
the runners series.sh and photocraft.sh beside them). Images: round 11b's, from work/night-1201.

## Cause

Two things, both in host/input/input.mjs since b2ca6f95b/97750e13f:
- A key event without a code that types a character was dropped always (the rule for Firefox's
  phone keyboard, whose letters also reach the textarea). Without the textarea's focus, as for a
  program holding the lease after a press on its frame, its text reached nothing: the probe's 😀
  (Chrome's key event with text and no code; Firefox's dispatched one). Before, it went as a key
  whose `key` is its text, which SDL's backend and the terminal type.
- The page stopped reading `compositionend`'s data: it reads the textarea's changes. The tests'
  bare `compositionend`, which changes no textarea, typed nothing. A real input method writes its
  composition into the focused textarea, which the page did type, but each step as it came: for a
  program holding the lease, SDL read the steps as committed text (TEXTINPUT) with Backspace keys
  between them, and X, which reads keys alone, had its line Backspaced for text it never got.

How a lease holder got text before (b2ca6f95b^): each key's `key` (SDL types a one-character key
not composing), and `compositionend`'s data as a text record. X: keys only, both then and now.

## Fix

- A key without a code is the textarea's only while the textarea has the focus; elsewhere it is a
  key, as before phone-controls.
- A program holding the lease reads a composition once it ends: the textarea's input while
  composing is not typed for it, and `compositionend` types the change. The shell still gets a
  composition as it is typed (its line editor takes the steps and Backspaces exactly). The phone
  keyboard's letters (Gboard's insertText in Chrome, Firefox's code-less keys) do not compose, so
  they still type at once.
- Tests drive an input method as the browsers make one (`compose` in test/browser.mjs: Chrome's
  `Input.imeSetComposition` steps and `Input.insertText`; in Firefox Playwright's insertText, a
  TextInputProcessor composition): shell-browser's packet-boundary case, sdl2-browser's 日本語 in
  the textarea the bar's Keyboard focuses, and phone-browser now types é, 😀 and a composition at
  the shell and to the lease holder (TEXT records, no Backspace keys).
- X: Xsdl has no text path (it reads SDL_KEYDOWN alone), so é, emoji and CJK do not reach X
  clients, as before phone-controls. Giving it one changes Xsdl and rebuilds what pins
  xorg-server: not page-side; the lead files it as its own task, for the next round's batch.
- PhotoCraft (round 11b's GPU stage, demos/photocraft/test/photocraft-touch-browser.mjs:54, "a bar
  without a program's buttons"): the test's expectation is outdated, not the page. photocraft-photos
  declares no touch@0 (its REQUIRES HOST lines), so it never holds touch@0's lease and reads no
  fingers itself; it holds the input lease and the page's fingers are its pointer. phone-controls
  gives such a program, the X desktop's way, the bar's keys and Keyboard on a hoverless touchscreen
  (its task's claim that PhotoCraft holds touch@0's lease was wrong). The assertion dates from
  22e4fe3d9, "the page's Paste only beside a program's buttons": its point was no Paste beside no
  buttons. It now expects the phone's keys and Keyboard, and no Paste; PhotoCraft's fields take the
  bar's Ctrl and the phone keyboard's text as an X window's do.
- docs/display.md is a dolly-docs SOURCE, so its line waits for the next round's batch. It says
  "The phone's keyboard: its text arrives as it is typed (autocorrect's too), for a program holding
  the lease as a US keyboard's keys", which leaves out the rest; it becomes: "The phone's keyboard
  or an input method: its text arrives as it is typed (autocorrect's too), for a program holding
  the lease as a US keyboard's keys and as text what that keyboard lacks, a composition once it
  ends."

## Seen (round 11b's suites, 11 December)

The suite logs are in work/night-1201/build/round/suites.log.

- `test/shell-browser.mjs` fails in Chromium at line 76. The test dispatches an IME composition
  (`compositionend` on `#keyboard`) that straddles the 88-byte input packet boundary, with a BOM,
  あ and 😀 at its end. The command never reaches the shell: `composed.txt` is never written.
- `demos/sdl2/test/sdl2-browser.mjs` fails at line 70. `./probe input` receives "aB!éxx ✓" where it
  expects "aB!é😀xx日本語 ✓". The emoji and the composed 日本語 are lost for a program holding the
  input lease.
- The suites last passed in round 10o. 11a's suites never ran, so 11b is the first round with
  phone-controls (b2ca6f95b, 97750e13f, merged 1246346e2).

## Likely cause

phone-controls made the textarea the phone keyboard's: each change of it goes to the guest as typed,
and as a US keyboard's keys for a program holding the lease. Before, the page read
`compositionend`. Either a composition no longer types at all, or for a lease holder it can only
become US keys, so anything beyond them is dropped. A desktop IME (Japanese, Chinese) or an emoji
picker would lose its text the same way, so this is a real regression, not a test's.

## Why it was missed

phone-controls' ten-run series covered phone-browser, desktop-phone-browser and touch-browser, but
not the existing tests of the same input path, shell-browser's IME case and sdl2-browser's input
probe. Every test that exercises the changed code runs before a merge.

Fix: docs/development.md's "What to run after a change" names the tests that type through
host/input/input.mjs, each to run alone in each browser before a merge of an input change.

## Done when

- Composed text and any Unicode (BMP and beyond) reach both the shell and a program holding the lease
  (SDL; X through its text path), in Chrome and Firefox. The phone keyboard's behaviour from
  phone-controls still holds.
- shell-browser, sdl2-browser, phone-browser, desktop-phone-browser and touch-browser each pass 10 of
  10 alone per browser.
- The fix is page-side only, so no round is needed. Check it with `scripts/core-impact.sh`.

## Closed, 13 December 2026

The fix (97dc7fa4b, 79fde2c94, dade42984) went in with round 11g's batch; round 11m (e2a047a0a, main 288974750) passed its suites and GPU stage, shell-browser and sdl2-browser included. X's text path stays with task x-text-input.
