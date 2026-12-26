# A tap on a program's terminal does not bring up the phone's keyboard

- STATUS: OPEN
- PRIORITY: 50
- TAGS: next,page,phone

**What was to be done, and what stopped it.** A tap on Every byte's terminal is to bring the phone's keyboard. No program can ask for
it: the page opens the keyboard only where its own terminal has the screen.

**Seen** (26 December 2026, Chrome at 390x844 with touch, build on 9600): after a tap on the terminal the page's body has the focus. The page's
bar shows Keyboard only after the first touch; pressed, the text field has the focus and typing works.

**Where.** `host/input/input.mjs`: `endFinger` calls `openKeyboard()` only where `!leased()`; a press under a lease blurs the text field.
`docs/display.md` says so on purpose: "with a lease Keyboard, which opens the phone's keyboard a tap does not." A browser opens
the keyboard only inside the user's own tap, so a program's answer to a touch record comes too late to do it.

**Ways to do it**
1. A program says beforehand where text is typed (a rectangle, or none); the page opens the keyboard itself when a tap ends in it.
   Every terminal and text field of cher, whitney and the demos could use it. It is a new word in a host module's contract.
2. The bar shows Keyboard from the start where the pointer is a finger, not after the first touch. Page side only, smaller, still a second tap.

Not to be done by a demo alone.
