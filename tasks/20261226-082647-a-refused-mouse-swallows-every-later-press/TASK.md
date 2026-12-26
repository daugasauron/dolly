# A refused mouse swallows every later press

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: input,page,games,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

Found 26 December, agent 05, by reading host/input/input.mjs on round/unlock (e4671b1c4), after a play in which two pulls
with `requestPointerLock` refused left one line instead of two.

- A program asks for the mouse with `dolly_input_set_pointer_relative(1)`. While it asks, `pointerdown` (line 693) only calls
  `requestPointerLock` and returns: the press is not passed on.
- When the browser refuses, no `pointerlockchange` comes, so the program gets no CAPTURE event. It keeps asking, and every
  further press is lost. Moves and releases still arrive. The comment there says the program "keeps absolute pointer input".
- Number: 1 of 2 pulls moved its number in that play (tenb, tree-05ze). The second play with the program's mend is still to come.
- Any program that asks once and waits is open to it: games in an embedding without pointer lock, or in Chrome shortly
  after Escape.

What would mend it: on a refusal (the promise's catch, or `pointerlockerror`) pass the press on, or post `input-capture` with
`captured: false`. The gorge works round it: it stops asking 0.6 s after a request that brought nothing, and after two such
in a row asks no more.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
