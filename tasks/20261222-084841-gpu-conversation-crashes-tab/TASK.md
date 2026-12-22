# A hostile GPU conversation ends Chrome's tab

- STATUS: OPEN
- PRIORITY: 140
- TAGS: gpu,security,page,0.1.12

Found by the core tests' agent (22 December): hostile-kernel's `records:gpu` with seed 9 ends Chrome's renderer
every time, on the hardware adapter and on SwiftShader, at about 280 MB. Seeds 1, 3, 5, 7, 11 and 43 pass; the test uses
43 alone, so it does not show this. A program can so end its own tab, and what was not saved with it; nothing seen
leaves the tab. Whether the fault is gpu@0's or Chrome's is not known, and that is the first question: a trusted
script that a guest can crash is the perimeter's business, a renderer's own crash is Chrome's.

Repeat, in a tree with the images (gpu-crash-seed9.mjs is here):
`SEED=9 N=1 HK='["records:gpu"]' node gpu-crash-seed9.mjs chromium`
Done when the records that do it are known and gpu@0 refuses them, or Chrome's fault is shown, and the test runs seed 9.
Also seen: a hostile answer to `exports:console` ends the session with a raw TypeError; contained, a poor message.
