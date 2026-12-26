# The native gpu@0 takes a shader that Chrome refuses

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: gpu,test,errors,tools,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- **What stopped it:** glass-harp ran natively and ended in Chrome at its first pipeline (`glass-harp: trace: Invalid argument`), after a build and a wait for the card. `(gone >> i & 1u)` mixes `>>` and `&` without parentheses; WGSL's grammar forbids that. Chrome 156 says `124:17 mixing '>>' and '&' requires parenthesis`; the wgpu of the native proof (`scratch-09/hw`) takes it without a word. The program itself got only `Invalid argument`.
- **Where, and ways to do it:** a check of a demo's `.wgsl` by Chrome before its build (`scratch-08/tint.mjs FILE...`, 7 s on the card), as a step of `npm run image`'s tests; and gpu@0 giving a program the compiler's line, which the page has.
- **How to know it's done:** a shader with `(a >> b & 1u)` fails the check with its line and column, and a program's failed pipeline can print that same line.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
