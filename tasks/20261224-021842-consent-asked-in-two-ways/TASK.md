# The page asks for the microphone with a hand-made question that can pile up, outlive its program and not be answered by keyboard

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,core,microphone,boundary,host-modules,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
In a session that enabled the microphone itself (`nena@0`), the page asks its user before the browser does: `asked()` and `consent` in
`host/microphone/microphone.mjs:28-51`. Read from the code:

- **Questions pile up.** `consented ||= await asked(mount)` remembers only a yes. A program that opens, closes and opens again before an answer
  puts one more dialog on the page each time, all at the same place.
- **No is forgotten.** The comment says "once a session"; after Refuse the next open asks again at once. A program can ask in a loop, which wears
  a user down to a yes. This is a program's power over the page's own permission question, not a way round it. Upload and html have a
  quiet time of 2 seconds after a cancel for just this (`host/upload/transport.mjs:9`, `host/html/html.mjs:7`).
- **It outlives its program.** `release` (`host/microphone/provider.mjs:69-76`) and dispose do not remove it. Allow, pressed after the program
  that asked has gone, stands as consent for every later one.
- **The keyboard cannot answer it.** The module has no `claimsKey`, so the page gives keys to the running program (`host/input/input.mjs:389`)
  also while a button of the question has the focus. Download, href, html, build and the refusals list all have one.
- Its colours are written in (`:35-36`), not the page's `--dolly-ui-*`.

The motion branch (`swarm/motion-0`, `host/motion/motion.mjs`, `question`) has met the same need and wrote a second one: a row under the bar, not
a box in the middle; asked once a page, a No remembered, removed when the program closes, deaf for 500 ms to a tap already on its way. It
is the better of the two, and has no `claimsKey` either. A camera or a location would be a third.

## Ways to reconcile
1. Recommended: one `ask(module, text)` among what the page gives each module (beside `indicators`, `page/browser.mjs:220`): one question at a
   time, the answer kept for the page's life both ways, withdrawn when its lease ends, its keys claimed, motion's row and delay. Microphone and
   motion use it. Page only: it rebuilds nothing. Best before `motion@0` merges.
2. Mend the microphone alone: about ten lines, and the third module writes a third.

## Done when
- A program that opens and closes the microphone 20 times shows one question; after Refuse it shows none; when it ends, the question goes.
- Tab and Enter answer it, and the program sees neither key.
- One function in the page draws both modules' question.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
