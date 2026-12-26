# Every byte and "Dolly from the inside" become one demo

- STATUS: OPEN
- PRIORITY: 330
- TAGS: release,demos

## The owner's words, 26 December 2026

> "every byte of this computer" - I don't like the fish thing the other stuff is ok. [...] I still don't like "Dolly from the inside", bake it together with the "every byte of this computer" and make the graphics simpler? Similar to the git compile thing with some beams.

## State, 26 December 2026

In charge: 07. Branches `swarm/inside` (on 0.1.12's images, played) and `swarm/inside-unlock` (on round/unlock, not built yet). demos/every-byte; demos/machine and the aquarium are gone.

- The ground is every file, a light for so many of its bytes. A program that runs is its own file, stood up; those of a command stand in a row as they began, the shell and `banner` behind them. Beams are what the calls carried, from the programs' tapes, with the names or words on them.
- First touch: a letter of `banner`, a running program, pulled up or down. It is a byte of its memory, and the banner goes on with it.
- `cc` makes a.out: the new file gets its lot, time slows there, then a.out stands up.
- Played in Chrome on the card, one play each at a load of 20 to 30: first letters after 2.7 s (PC) and 3.1 s (phone size, 390x844 at 3). The display's frames, untouched: median 19 ms, worst 66 (PC); 17 and 20 (phone size). The pulled letter differs 72 ms (PC) and 43 ms (phone size) after the finger's move; earlier builds on the PC gave 47 to 151. Longest gap while a command is shown, filmed: 150 ms (PC), 233 ms (phone size).
- Filming halves the PC's pace, so film figures of the PC say little. The smoothing was no cause: with at most 1 and at most 4 rays a pixel the pace was the same, and the program stayed at 1 under that load.
- Its own test is green in Chrome and in Firefox 162. The page in Firefox at 1280x800, not filmed: median 17 ms through all three commands, worst 51 (ls), 236 (cc), 72 (curl).
- The page writes "preparing 91.6 MiB WebAssembly executable" at `cc`: it drops a module over 64 MB five seconds after its last process ended, so starting the compiler once unseen does not help. The demo's terminal leaves those two lines out.
- One play of the frozen copy in Chrome had a gap of 2.65 s while `ls` was shown; the next play of the same copy had none above 0.13 s. Cause unknown.
- `curl https://api.github.com/zen` was seen to fail only: the test box has no network. example.com, asked before, sends no CORS headers, so it would have failed for every visitor.


The order:

- The aquarium with the fish goes.
- `machine` as a demo of its own goes; what it shows (programs, the kernel, what passes between them) moves into Every byte.
- The graphics get simpler: the language of `rise` (Git being compiled), with beams for what passes between the parts.
- From the finger to the changed picture took 0.4 to 0.5 s on 26 December: something answers within 50 ms.

## Done when

One card on the landing page; no fish; no machine card; played in Chrome, Firefox and at phone size.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.
