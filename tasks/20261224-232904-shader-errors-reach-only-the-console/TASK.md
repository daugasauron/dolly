# gpu@0: a program whose shader is refused learns a number, not the line

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: gpu,host-modules,unlock,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** In `glass` one edits the shader of a running game. A wrong line should show its message beside the code. The program gets EINVAL from its BATCH call; the compiler's text, with line and column, goes to the page's console (`host/gpu/worker.mjs`, `getCompilationInfo`), which nobody in the page sees.

**The number asked for.** One text for each refused batch, a few hundred bytes. Seen on 24 December in Chrome: glass says "the card refuses this code: the last still draws", and no more.

**Who meets it.** Anything that lets one write WGSL inside Dolly, and every port that looks for its first fault without the browser's console: Godot's own message ends in "the page's console has the provider's message".

**Ways to do it.**
- READ of a well-known number gives the last refused batch's text, as it already gives the frame. No new operation; the text is the page's own words about the program's own code.
- The text comes back in the BATCH's reply, which is empty today.

**Done when** a program that sends a shader with a wrong word can print the line, the column and the message.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
