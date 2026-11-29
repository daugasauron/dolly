# desktop-xonotic-browser fails in Firefox, a different way each round

- STATUS: OPEN
- PRIORITY: 175
- TAGS: 0.1.9,bug,desktop,xonotic,firefox,gpu

The desktop Xonotic test (demos/desktop/test/desktop-xonotic-browser.mjs) passed in Chromium in
every GPU stage of 29-30 November and failed in Firefox in all four:

| Round | Machine | Firefox failure |
| --- | --- | --- |
| 019v | my video takes (Donna, Wine) running beside it | replay-window: "it had ended when it was first looked at" |
| 019v, the stage again | quiet | after the replays, "Xonotic: no focused window", where the screenshot a moment later shows its frame focused (fixed: d5f403567 looks for 10 s) |
| 019x | two spare CPUs pinned to light work | match-window: 5 frames sampled, 9.3 frames a second at its end, the last two nearly flat (707, 711 colours; changed in 833a9b183 to most of the last five) |
| 019y | quiet | replay-window: "it had ended when it was first looked at" |

In 019v's stage again Firefox drew the match at 85.5 frames a second in the window; in 019x at 9.3.
The window replay is `xonotic -benchmark live` of the match `+record live` wrote; the test waits for
its window (taskbar and changed pixels) and then samples until the taskbar goes, and in Firefox the
replay was already over at the first look. Not known: whether that replay ran at all (window.log in
/home/dolly/.xonotic/data is read only at the test's end), why Firefox's rate varies tenfold.

Because of it, round 019y has no verdict and the 0.1.9 candidate served on 30 November at about
03:30 is not signed by release-checklist.sh; work/rc019y/chain.sh reruns the suites and GPU stages.

## Done when

The Firefox replay's end is measured (its window.log, timings) and either the game or the test is
fixed, and the test passes in Firefox in two GPU stages running.
