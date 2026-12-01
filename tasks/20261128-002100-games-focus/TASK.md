# Desktop: two games at once, the pointer captured by one window and the keys going to another

- STATUS: CLOSED
- PRIORITY: 165
- TAGS: bug,desktop,x11,games,owner,0.1.9

The owner (2026-11-28, 00:15), on the desktop served on 9069 (main `9325cc926`): "when I start
multiple games at the same time, the one thats in "focus" is buggy, like one window receives mouse
capture but the keyboard goes to another."

The pointer capture is per window: Xsdl grabs for an SDL game (`_DOLLY_POINTER_CAPTURE`), and
x11-window grabs for Godot's games. The keys go to X's input focus, which IceWM moves on a click.
Not yet reproduced. To find out:
- which pair of games (SDL and SDL, SDL and Godot, Godot and Godot);
- whether the capture follows the clicked window (Xsdl's deferred grab, x11-window's own grab);
- whether IceWM's focus follows a click while another window holds the grab.

## Done when

Two games started together each take the pointer and the keys when clicked, and give both back at
Escape, in Chromium and Firefox (a desktop test with two games).

## Reproduced and cause (28 November, 00:50)

`work/desktop-serve6/build/probe/focus-capture.mjs` (Chromium, main's desktop): Airtime started from
Ghostty, Ghostty clicked, then Airtime clicked. The click captured the page's pointer for Airtime,
but the line typed then ran in Ghostty, and Airtime stayed under Ghostty
(`build/desktop-evidence/chromium-focus-after.png`). Xsdl grants a game's grab at the press in its
window before the press goes anywhere (`sdlButtonPress`), so IceWM, which focuses and raises at a
click, never sees that click. Xsdl also kept only one game's request, the last one's: a game that
asked once (Godot through x11-window) lost it to the next game that asked.

Fix (`fix/desktop-owner-1128`, `26b869c66`): each game's request is kept, and the press goes where it
lands first. The game's grab follows once no other client's grab holds the pointer (IceWM's, as it
focuses and raises), within the second the browser lets that press capture the pointer. To verify:
the probe and the desktop tests that capture (airtime, games, xonotic), in both browsers.

## Verified (28 November, 02:40)

On the fixed Xsdl (`work/xsdl-1128`, display :155): the probe's click into Airtime with Ghostty
focused now raises and focuses Airtime, and the line typed goes nowhere near Ghostty. The Airtime
desktop test gained that case (`2abbde9d2`: Ghostty focused, then the capturing click must focus
Airtime): it fails on main's Xsdl ("left the focus elsewhere") and passes on the fixed one in
Chromium and Firefox. The games test (ClassiCube, Seven Kingdoms) passes in both too. In round 019o.

The probes and screenshots named above are kept in `work/evidence-2026-11-28/` (`probe-desktop-serve6`,
`probe-xsdl-1128`, `probe-donna-mem`): those trees were retired.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): verified on 28 November (above), in every round since.
