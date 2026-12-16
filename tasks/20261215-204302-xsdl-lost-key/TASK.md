# A key typed into an X program can be lost under load (Xsdl's text gate)

- STATUS: OPEN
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
