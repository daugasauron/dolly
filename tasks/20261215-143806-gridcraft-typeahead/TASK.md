# GridCraft drops keys typed while another widget closes or an edit starts

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: gridcraft,input,demos

Found by lane A while tracing round 11p's desktop-clipboard failure (15 December 2026): GridCraft's
grid ignores keys while another widget still holds the focus (`grid/keyboard.rs`, `keyboard_elsewhere`),
so a key typed while Go To closes is lost. Its own test notes that keys sharing a frame with an edit's
first character are dropped too. A user typing ahead after Ctrl+G, Return loses characters; with copy
mode active, the following Return pastes the last copy instead. Native spreadsheets queue typed-ahead keys.

Done when: keys typed during Go To's close and at an edit's start all reach the cell, in order, shown by a
browser test that types ahead without pauses (10 of 10 alone per browser).

## Closed (18 December 2026, 18:59)

Not done: GridCraft is not a focus.
