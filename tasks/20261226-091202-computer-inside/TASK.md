# Every byte and "Dolly from the inside" become one demo

- STATUS: OPEN
- PRIORITY: 330
- TAGS: release,demos

## The owner's words, 26 December 2026

> "every byte of this computer" - I don't like the fish thing the other stuff is ok. [...] I still don't like "Dolly from the inside", bake it together with the "every byte of this computer" and make the graphics simpler? Similar to the git compile thing with some beams.

## State, 26 December 2026

Not begun. First in charge: 07.

- The aquarium with the fish goes.
- `machine` as a demo of its own goes; what it shows (programs, the kernel, what passes between them) moves into Every byte.
- The graphics get simpler: the language of `rise` (Git being compiled), with beams for what passes between the parts.
- From the finger to the changed picture took 0.4 to 0.5 s on 26 December: something answers within 50 ms.

## Done when

One card on the landing page; no fish; no machine card; played in Chrome, Firefox and at phone size.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.

16:15, agent 07: after `cc`, a.out sometimes gets no lot in Firefox. Cause: Firefox's clock steps by 0.02 ms, so the last write and the
close can carry the same time, and the sort in the demo's story.mojo may swap them. Seven Firefox recordings replayed 100 times each: the
three with equal times lost the lot in 50 to 76 of 100, the other four never; with a sort that keeps the order none did. Pressing `cc` in
the browser test did not catch it (10 of 10 passed on the old images), so the test also replays 20 files with equal times. Still to come:
that test red ten times on the old images, then on the mended ones ten times in Firefox and five in Chrome.

## The branch's record

In charge: 07. Branches `swarm/inside` (on 0.1.12's images, played) and `swarm/inside-unlock` (on round/unlock, with the landing card; handed to R4 at 6020aa74c, not built yet). Frozen as played: work/swarm/serve-07-inside2. demos/every-byte; demos/machine and the aquarium are gone.
- The ground is every file, a light for so many of its bytes. A program that runs is its own file, stood up; those of a command stand in a row as they began, the shell and `banner` behind them. Beams are what the calls carried, from the programs' tapes, with the names or words on them.
- First touch: a letter of `banner`, a running program, pulled up or down. It is a byte of its memory, and the banner goes on with it.
- `cc` makes a.out: the new file gets its lot, time slows there, then a.out stands up.
- Played in Chrome on the card, one play each at a load of 20 to 30: first letters after 2.7 s (PC) and 3.1 s (phone size, 390x844 at 3). The display's frames, untouched: median 19 ms, worst 66 (PC); 17 and 20 (phone size). The pulled letter differs 72 ms (PC) and 43 ms (phone size) after the finger's move; earlier builds on the PC gave 47 to 151. Longest gap while a command is shown, filmed: 150 ms (PC), 233 ms (phone size).
- The last build, one play each at a load of about 30: finger to letter 45 ms at phone size, 113 and 76 on the PC, so 50 ms is not met there. Firefox on the PC: median 17 ms, worst 255 (cc).
- Filming halves the PC's pace, so film figures of the PC say little. The smoothing was no cause: with at most 1 and at most 4 rays a pixel the pace was the same, and the program stayed at 1 under that load.
- Its own test is green in Chrome and in Firefox 162. The page in Firefox at 1280x800, not filmed: median 17 ms through all three commands, worst 51 (ls), 236 (cc), 72 (curl).
- The page writes "preparing 91.6 MiB WebAssembly executable" at `cc`: it drops a module over 64 MB five seconds after its last process ended, so starting the compiler once unseen does not help. The demo's terminal leaves those two lines out.
- One filmed play had a hole of 2.65 s at `ls`. It is the film's, as far as measured: in ten openings without a film no gap was over 200 ms, and in six filmed runs the film once had a hole of 1.5 s while the display's longest pause was 95 ms.
- Hand to letter without a film (the canvas read at each picture, 40 jumps, 1280x800, load about 27): Firefox median 32 ms, p90 38, worst 92. Chrome median 61 and 73, p90 91 and 102, worst 102 and 125. The program is the same, so what is over 50 ms arises in Chrome's way from the hand to the canvas. Not looked into further. Drawing later in each picture's time might save half a picture and could drop some under load: not done.
- `tape.c` and `glass.c` are built in the recipe of `every-byte-tape`, by the clang and lld of `zig-llvm`, itself built inside Dolly; no Wasm file of theirs is in git. Dolly's own `cc` links whole programs only. Played and tested so in both browsers.
- `curl` of api.github.com/zen fails in the test box, which has no network. The coordinator pressed it in Chrome with a network, in the build before the last: 200, and the sentence came. It ended without a line end, so the command now has `-w '\n'`. example.com, asked before, sends no CORS headers.
- On the release's images (R4's copy, 26 December 15:28, one play each): all three commands play in Chrome at PC size (load 6 to 19) and phone size (24 to 40) and in Firefox at PC size (12 to 19). `curl` showed its error only: no network in the box.
- There a.out's lot was missing after `cc` in Firefox in 4 of 10 openings, in Chrome in none of 12. Firefox's clock moves by 0.02 ms: in 3 of 14 recordings of `cc` the last write into a.out and the close have one time, and the demo's sort did not keep equal times in order, so the file was closed before it was written. Replayed 100 times each, those three lost the lot in 50 to 76 replays, with a stable sort in none.
- The test gives the demo a recording of 20 files, each opened, written and closed at one time: on the images without the mend red 10 of 10 in Firefox. `cc` alone, as the test first had it, was green 10 of 10 there and proves nothing. With the mend, on `round`'s images: green 10 of 10 in Firefox (load 42 to 60) and 5 of 5 in Chrome (42 to 54).
The order:
