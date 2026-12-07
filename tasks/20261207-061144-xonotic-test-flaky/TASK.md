# desktop-xonotic-browser fails now and then in fullscreen frame sampling, in either browser

- STATUS: OPEN
- PRIORITY: 90
- TAGS: test,gpu

Round 10 of 0.1.10 (7 December 2026), on :148: passed in the first gpu stage; then failed in Firefox
twice ("Xonotic: no focused window" after replay-fullscreen sampled 0 or few frames, 0.0 fps at the end
of replay-window); run alone at 06:00, Firefox passed and Chromium failed "match-fullscreen: its frames
show the world, not a flat surface" (frames read "shown"). The game played and replayed each time.
The changes between the passing and failing runs touched libdolly-upload only (2b8c33bf2).

Done when the test's fullscreen sampling waits for frames the game drew, and five runs pass in both
browsers on :148.

## 7 December, 10:40

Round 10 from seed (572adb363 + pins): Xonotic failed in Firefox again; its failure screenshot
(build/desktop-evidence/firefox-failed.png in work/night-1201) is all black: Firefox stopped presenting
the page after the fullscreen replay while Dolly's frame counter still rose. The same run's Godot GPU
test timed out waiting for the editor and the local LLM test ran out of GPU memory in Chromium
(MiniCPM5-2B, 3.4 GB on a 12 GB card), both passing in round 10's first GPU run.

## 8 December, 01:45

Round 10h (1f7e714e3, typing paced): Xonotic failed in Firefox with "no focused window" after the
fullscreen replay, but this time the failure screenshot shows the window framed and focused: the
frame came just after windowFrame's 10 s. It now looks for 30 s (91ab82e55). The black page of
7 December was not seen.

The local LLM's out of memory had a cause in the engine's client, not the test: a context of a
million tokens fills 11.1 of the card's 12.2 GB before it is refused (nvidia-smi each second), the
refused engine keeps it 9 to 18 s while it exits, and the client started the next engine at once.
Fixed in ea399a18e (the next load waits for the engine before it to exit); two runs alone on round
10i's build passed, the next model loading only once the 11 GB were freed.

## 8 December, 05:50

Round 10i (8b056ddc3): suites passed; the GPU stage passed Xonotic, theme and the local LLM, and
failed two others:
- desktop-airtime in Chromium: "the title bar's close button did not close it". The failure
  screenshot (build/desktop-evidence/chromium-failed.png in work/night-1201) shows Airtime focused,
  its mouse given back by Escape, its close button unpressed by the test's click; Firefox passed.
- godot-gpu in Firefox: its 25-minute deadline closed the browser at the editor step (line 270), as
  on 7 December. Chromium took at most 15 minutes.

The GPU stage runs again on the same commit (dolly-round-seed10k, 05:51) with each test's end
timed (/tmp scratch gpu-times-10k.log, copied here after).
