# GridCraft drops the other keys of the frame that starts a cell's edit: Pi's typed values lost keys

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: craft,x11,bug,pi

## State (6 December 2026)

On `fix/craft-keys`: Pi's desktop tool types a key every 100 ms instead of every 15 ms
(`demos/pi/desktop/desktop.js`), and the desktop clipboard test types values into GridCraft on
the desktop, at a person's pace on the page's keyboard and with Pi's own xdotool commands, and
reads each back exactly. On round 7's images (9b3dca9bf with the branch's files), with the tool at
15 ms a key the test failed in Chrome (0.65 became 65); at 100 ms it passed in Chrome and Firefox.
Left: the merge, and the pi-desktop package and that test in round 8. GridCraft's own behaviour
is upstream's and is not patched.

## The report

The video agent, 6 December, round 7's images (`work/videos-2026-12-06/README.md`): in GridCraft's
window on the desktop, Pi's 0.50 became 50 (#NUM!) and its -0.812 became -812, in both final takes.
Pi typed with its desktop tool: `xdotool type --delay 15`, after Ctrl+G and the cell's name.

## Cause

Upstream GridCraft takes a frame's events together. With a cell selected, the first character of
a frame starts the cell's edit and the grid returns, dropping the frame's other events
(`crates/ui-egui/src/grid/keyboard.rs`, `keyboard()`: `seed_editor(app, text); return;`); the
cell's TextEdit only has the keys from the next frame. So the keys that reach GridCraft in the
same frame as a value's first one are lost, on any platform. On Dolly a frame takes long enough
that keys 15 ms apart share one when the first arrives while GridCraft draws, as it does scrolling
to the cell Go To named; at a person's pace they do not. The test at 15 ms a key passed twice with
its cell in view and failed with one Go To scrolled to. A value's first key was lost
too at times (-0.812 became 0.12), typed 30 ms after Go To's Enter; not traced, likely the grid
taking no keys while focus is still on the closing dialog's field (`keyboard_elsewhere()`).

Dolly's input is not the cause: Ghostty on the desktop takes whole commands typed at once
(this test's and the probe's), and every key typed at a person's pace reached the cell.

## Evidence (6 December, 9076 = round 7's images, Chrome 156 and Firefox on Xvfb :148)

`work/craft-keys-evidence/probe-keys.mjs` and its logs: Playwright's keyboard on the page, each
key held, then a gap; each value typed after Go To into an empty cell and read back by Ctrl+C and
a paste beside Dolly. Exact values per path and pace:

| path | 70+110 ms | 30+30 ms | 7+8 ms | all at once |
|---|---|---|---|---|
| Chrome, /gridcraft-sales/ | 3/3 | 3/3 | 2/3 (0.50 to 50) | 0/3 (0, -812, 1) |
| Chrome, /desktop/ | 3/3 | 3/3 | 1/3 (-0.812 to 0.12, 123 to 13) | 0/3 (empty, -, 1) |
| Firefox, /gridcraft-sales/ | 3/3 | 3/3 | 3/3 | 0/3 (0, -, 1) |
| Firefox, /desktop/ | 3/3 | 3/3 | 3/3 | 1/3 (0, 13) |

All at once, Firefox's page shows the rule bare: 123 became 1, -0.812 became -, 0.50 became 0.

xdotool in the desktop session (Chrome), each action its own process as Pi runs them: Ctrl+G, the
cell, Return, the value, Return. `--delay 15`: 0.50 became ".", -0.812 became 12, 123 became 1.
`--delay 100`: all three exact. Aside, not traced: in three runs (Chrome and Firefox)
`xdotool key F5` did not open GridCraft's Go To, so the cell's name was typed into the cell; the
page's F5 opens it, and so did xdotool's Ctrl+G.

The branch's test, in the same tree (`work/craft-keys-evidence/clipboard-test-15ms.log`, `clipboard-test3.log`):
at 15 ms a key, Chrome, "0.65 !== 65"; at 100 ms, Chrome and Firefox passed (07:57 JST).

## Done when

`fix/craft-keys` is merged, and in round 8 the desktop clipboard test passes in Chrome and Firefox
with its typed values.

## Closed, 9 December 2026

`fix/craft-keys` is in v0.1.10 (Pi's tool types a key every 100 ms). Round 10o (`b08125a3f`) passed
`desktop-clipboard-browser.mjs` in both browsers, and the hunt of 9 December ran it 5 more times a
browser, all passed (`work/rc0110/hunt/summary.log`). GridCraft's own drop is upstream's and stays
unpatched, as decided above.
