# A key typed into an X program can be lost under load (Xsdl's text gate)

- STATUS: CLOSED
- PRIORITY: 550
- TAGS: input,x11,desktop,no-flaky-tests

Found by lane A on 16 December 2026 while rerunning desktop-clipboard on round 11q's images in Firefox
(load 8-12): typing `wordcraft > /tmp/wordcraft 2>&1 &` into Ghostty gave `2>& &`: the 1 after Shift+7
never arrived. The page counted no input@0 drop, so the key was lost after the page.

Lead (code, not yet measured): Xsdl's sdlKeyDown sends a printable key without Ctrl or Alt only if a
TEXTINPUT follows it in SDL's queue (`if (!typed) return;`). Dolly's SDL sends no text for a record with
the composing flag or a Ctrl/Meta modifier, so such a record is dropped silently. Not a regression of
round 11q's repeat change (bb63ce32b; reasoning in lane A's report, PLAN.md 16 Dec 05:5x).

Keys to a focused terminal must act natively (owner, 9 December): a lost key is a defect, not noise.

Done when: the cause is measured (the page's keydown flags around a lost key), fixed so no printable key
is dropped, and a typing test that floods text under load loses nothing, 10 of 10 per browser.

## clipboard-diag, 16 December 2026 (07:09 to 07:42)

The clipboard test's diagnostic copy (key records logged), 10 runs in Firefox on :151 beside
deep-hedger, godot-flyover-touch and desktop-xonotic looping (load 8 to 24): 10 of 10 passed, no key
lost (work/evidence-2026-12-16/clipboard-diag/runs). With the 6,560 + ~5,900 + ~11,000 diagnostic keys
earlier, the loss stays unreproduced outside the real test; the X key logger is the next step if it
recurs in a round's GPU stage.

## Measured, 16 December 2026 (lane A, until 07:20)

Two losses, both in desktop-clipboard's `opened("wordcraft > /tmp/wordcraft 2>&1 &")` in Firefox, after
the same steps (GridCraft: Go To C5:D6, Ctrl+C, copied()'s pasteBesideDolly; a click on Ghostty's strip;
1 s; keep(); type()): the 1 after Shift+7 (05:40, load 8 to 12, beside a build), then the line's Enter
(06:19, load 12 to 14, beside the GPU stage's neighbours). Screens: work/evidence-2026-12-16/
clipboard-verdict/screen-0540-lost-key.png, clipboard-neighbours/failed.1.png. In 22 earlier GPU-stage
logs (rounds 10h to 11p) no clipboard failure was a lost key.

Not reproduced in diagnostics that type into `cat > /tmp/typed` and count with wc, the page's key
records logged (postMessage of input-key, -text, -focus, -paste; window blur and focus; focusin),
beside the neighbours (deep-hedger and godot-flyover-touch on :148, desktop-xonotic on :149), load 9 to 17
(work/evidence-2026-12-16/clipboard-neighbours/, neighbours2/):
- 20 rounds plain: 6,560 keys, none lost;
- 18 rounds with a paste beside Dolly and a click inside Ghostty before each line: none lost;
- 13 rounds with a click on the wallpaper first (it leaves Ghostty focused: no passive grab): none;
- 60 rounds through IceWM's passive grab (a click into GridCraft, a paste beside Dolly, a click on
  Ghostty's strip, 1 s, then the line): 19,680 keys, none lost.
In every round the page sent every key record with flags 0 and no Ctrl/Meta, one focusin per paste
(beside-dolly), no window blur or focus. So the trigger is in desktop-clipboard's own steps before the
command (GridCraft's Ctrl+C and the browser's clipboard write, or its Go To), not focus or load alone.

From the code (X.Org 21.1.26, sdl.c), the only silent drop of a printable press is Xsdl's
`if (!typed) return;`: a press without a TEXTINPUT next in SDL's queue, which Dolly's SDL leaves out for
a record with the composing flag or Ctrl/Meta. xkbPrKeyEv.c drops only a press of a key already down
without key_repeat; GetKeyboardEvents makes such a press a repeat (an extra key, not a lost one).

Next, with exact commands (lane A stopped here; the tools are written):
1. The trap: desktop-clipboard's copy that logs the page's key records and dumps them when the
   command's window does not come within 240 s
   (work/evidence-2026-12-16/diag-tests/clipboard-diag-browser.mjs; to run, put it in
   demos/desktop/test/ of a tree serving round images, as work/lanea-r11p has it), 10 runs beside the
   neighbours: `systemd-run --user --unit=clipdiag --setenv=PATH="$PATH" -p CPUAffinity=8-15
   /home/daug/dev/dolly/work/lanea-pkgs/clipboard-diag-neighbours.sh 10`. Evidence:
   work/evidence-2026-12-16/clipboard-diag/ (runs, N.clipboard-diag-firefox-keys.json, the failure
   screenshots). A dump with the lost key's record present, flags 0 and no Ctrl, puts the loss after
   the page; the record missing or composing puts it in input.mjs.
2. If after the page: an X client that selects KeyPress and KeyRelease on Ghostty's window (several
   clients may) and logs each with its time, run in the desktop session beside the test. A key in
   its log that Ghostty did not type is Ghostty's; none is the X server's or Xsdl's. Or a debug line
   on Xsdl's two drop paths (`!typed`, `!code`), which needs an xorg-server build.

## Closed (18 December 2026, 18:59)

Not done: the X desktop is not the owner's environment (no X: aretha and cher), so its lost key is not pursued.
