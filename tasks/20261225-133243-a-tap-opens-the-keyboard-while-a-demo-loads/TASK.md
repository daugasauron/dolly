# On a phone, a tap while a demo loads opens the keyboard over half the page

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: page,touch,landing,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

(R1 saw it once, R5's answer, 25 December 2026)

**Seen** once in the Android emulator's Chrome, on the landing page: a quick flick over Dominoes while it was still setting up, and the page gave up its lower half as for the phone's keyboard. By reading, it closes with the demo's first picture; R1's next emulator run looks at that. If it stays, that is a fault of its own and comes first.

**Why the page can't tell by itself.** It knows whether a program has taken the display. A program that is still loading looks to it like a shell that waits for input; both print lines. Waiting a moment before opening is no way out, since a phone opens the keyboard only within the tap itself.

**The answer to try.** The image's intent tells them apart, and whoever embeds the page knows it: said once, a tap opens no keyboard, and the Keyboard button in the row still does, for the shell that turns up after an error. A plain terminal stays as it is: there a tap must open it.

**First to look at:** whether the page has a setting for an embedding that this fits into. A new one only if there is none. The page's side alone, no image is rebuilt.

**Done when** a tap and a flick on a loading demo leave the page its whole height on an emulated phone, in Chrome and WebKit, and a tap on a terminal still opens the keyboard.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
