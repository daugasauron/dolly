# X desktop: text beyond a US keyboard (é, emoji, CJK, an IME's) never reaches X clients; Xsdl reads only key scancodes

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: x11,desktop,input

## State (13 December 2026, 02:16)

Done on fix/x-text-input (work/laneb-x), not merged: c20e88b7b the change and its test, 38df19e32
the pins, 8e794dcdf the test's viewport. `scripts/core-impact.sh main HEAD`: "Rebuilds: its
images" (xorg-server, desktop and what reaches them; classroom and office INSTALL an
older xorg-server pin, 82e005cc, on main already). Built in work/laneb-xbuild (branch
fix/x-text-input-build: round 11c's pinned state 6ce63bde5 merged under it, whose images it holds;
not for main): xorg-server in 94 s, desktop in 253 s.

Ten runs alone per browser, 06:10 to 08:51 (work/evidence-2026-12-11/x-text-input/ten/,
summary.txt; runner run.sh and series.sh beside it). From about 07:50 lane A's load ran beside
(load average 25 to 40).

| test | Chromium | Firefox |
| --- | --- | --- |
| demos/desktop/test/desktop-text-browser.mjs (new) | 10/10 | 10/10 |
| demos/desktop/test/desktop-phone-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-games-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-window-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-fullscreen-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-packages-browser.mjs | 9/10 | 10/10 |

desktop-packages' one failure (Chromium run 1, 08:26, load average about 40): "the categories tab
did not come back" within 60 s of a click on amy-gui's tab, no key involved; its next run took
477 s. Not measured: whether the 250 ms hold is needed (the iroha passes with it).

The GPU tests that type into X, ten runs per browser, 21:25 to 00:03, on fix/x-text-input-run
(work/laneb-xonotic: round 11c's pins, the xonotic test fix 97cfec293 and this branch; xorg-server
and desktop rebuilt, byte-identical to the 06:00 build), Chromium on :154 and Firefox on :150 at the
same time, one test at a time on each (work/evidence-2026-12-11/x-text-input/gpu/, summary.txt with
the load and lane A's units, gpu-series.sh beside it):

| test | Chromium | Firefox |
| --- | --- | --- |
| demos/desktop/test/desktop-clipboard-browser.mjs | 10/10 | 10/10 |
| demos/desktop/test/desktop-xonotic-browser.mjs | 9/10 | 10/10 |

desktop-xonotic's failure (Chromium run 5, 22:31, load average 11, lane A's GPU stage beside):
"Xonotic: no focused window" at the last match, which its command asks in a 1024x768 window
(`+vid_fullscreen 0 +vid_width 1024 +vid_height 768`). The failure's screenshot
(desktop-xonotic-chromium-failed.png, kept in work/evidence-2026-12-12/laneb-xonotic/desktop-evidence/) shows the match
fullscreen at 1600x900, the size the earlier match saved in config.cfg, with the command's two bots
on stormkeep: the shell ran the command, and the three video settings did not take. Cause not
found. The command is ASCII typed with Shift, which this branch sends as before; not seen in the 26
runs on 11c's images without it.

## desktop-xonotic's Chromium run 5: what has been ruled out (12 December)

The branch was held out of round 11g until that failure is explained. Not yet explained; ruled out
so far (work/evidence-2026-12-11/xonotic-vid/, experiments in work/evidence-2026-12-12/laneb-xonotic/exp/):

- A mistyped command line: the last match's command typed as the test types it (gpu-desktop's
  `type`, a key every 20 ms) into Ghostty on the branch's desktop, headless, under round 11g's load
  (load average 25 to 42): 350 of 350 lines as typed (Chromium 200, Firefox 150; about 45,000 keys).
- Keys the branch drops (a printable press without text) or types as text: Xsdl instrumented
  (uncommitted, each such key logged): one key sent while composing showed as the one drop; 100
  command lines typed beside it, none dropped and none typed as text.
- An engine startup race: Xonotic started as the last match starts (its default fullscreen, a
  config of 1600x900, the command line windowed 1024x768), each start's mode read from its
  vid_restart line: 25 of 25 windowed on the page's display, 12 of 12 on the X desktop without a GPU
  (one typed loop, no typing between starts).
- The run's one key-related candidate: Xonotic's default vid_fullscreen is 1 (xonotic-client.cfg),
  so one lost key of "+vid_fullscreen 0" ('+', the space or '0') gives a fullscreen match at the
  desktop's 1600x900 (vid_desktopfullscreen 1), as run 5 showed.

Next: desktop-xonotic ten runs per browser on :154 with the instrumented Xsdl (a recurrence's log
says whether a key was dropped), then ten per browser on the uninstrumented build, its gate.

## The instrumented series and the gate (12 December)

- Instrumented Xsdl (the patch in work/evidence-2026-12-12/xonotic-instrumented/, never committed):
  desktop-xonotic Chromium 9 of 9 and Firefox 4 of 4 on :154 and :148 (then stopped for a quiet
  window), every run's Xsdl log 0 dropped keys and 0 characters typed as text.
- The gate, the plain branch rebuilt in work/laneb-xonotic (byte-identical to the 06:00 build:
  desktop ee6a9d39), desktop-xonotic ten per browser on :154 from 13:54 beside round 11i's images
  stage (load average about 20 to 25; work/evidence-2026-12-12/xonotic-gate/): Chromium run 1
  passed; run 2 failed at 14:24, "replay-window: it did not end" (its 600 s limit). The failure's
  screenshot shows the replay still drawing the match, its clock at 13:50; run 1 had replayed the
  window at 14.8 fps, against 15 to 35 (mostly 25 to 35) at load 2 to 15 the night before. Lead: a
  replay, the engine's benchmark, slows with the load past the stage's fixed limit; not measured
  whether run 2's frames kept coming. A replay involves no keys.
- From run 4 on, the gate's runs carry an uncommitted diagnostic in work/laneb-xonotic's test
  (work/evidence-2026-12-12/xonotic-gate/diagnostic.patch): a
  stage that does not end lists gpu@0's frames a second between looks and its looks (pass and fail
  unchanged; run 3 had already loaded the test without it).
- The gate ended at 02:15 on 13 December (work/evidence-2026-12-12/xonotic-gate/, notes.txt):
  Chromium 8 of 10, Firefox 6 of 8 counted (runs 5 and 6, which passed, ran beside
  dolly-fixes-11k-ten's busy loops and were ruled out by the coordinator). The four failures are
  the test harness's fixed limits, none in keys or Xsdl: replay-window's 600 s with the replay still
  drawing (Chromium runs 2 and 5, Firefox run 2: 8.4 and 11.0 frames a second through all 600 s,
  measured by the diagnostic), and desktop()'s 240 s wait for the page's boot (Firefox run 3, load
  26.6 beside those loops). Firefox runs 7 to 10, quiet, passed in 684 to 712 s.
- Those limits are replaced on fix/xonotic-stall (tasks/20261212-053654-xonotic-replay-load), which
  has its own series; this branch's gate is to be judged with it.

## Change (demos/x11/xsdl/sdl.c)

- A key goes as its keycode, as before, when its text in the page is one printable ASCII character
  without AltGr, when Ctrl, Alt or the logo key is held, or when it is no character's key (Enter,
  arrows, F-keys). Its other text goes as text, and the key not at all (é on KeyE, AltGr's @ on a
  German page). A character's key with no text (a dead key, a key pressed while an input method
  composes) goes not at all: X typed its US character before. SDL_TEXTINPUT on its own (TEXT
  records, a key without a code such as 😀) goes as text.
- Text: each character's keysym (Latin-1's own, else 0x1000000 + its code point) is bound to a
  spare keycode, pressed and let go, as xdotool types. Spare keys: no symbols, no modifier, above
  every keycode of SDL's keys (135), so that XKeysymToKeycode of a US key's keysym still finds the
  key (Xlib searches column 0 over all keycodes first: a lower spare bound to `space` would take
  IceWM's grabs). About 20 in the evdev keymap (149 to 255). The input thread picks the key with
  the keysym already, or the least recently used; the server binds it on SDL's keyboard and the
  core keyboard as it reads the press (an mieq handler for ET_KeyPress), [sym, sym], so Shift
  leaves it alone.
- Clients read a binding lazily (Xlib and GDK fetch the server's keymap as it is when they next
  look a key up), so a spare key gets no new keysym within 250 ms of its last use: a text with more
  new characters than spare keys waits for each twenty (the test's 47 kana).

## Found

- The page forwards keys pressed while an input method composes (Enter that commits, arrows and
  Space choosing a candidate, Backspace) to a program holding the lease as keys; SDL's backend
  drops only their text. Xsdl cannot see the COMPOSING flag: it now drops a character's key without
  text, but Enter, arrows and Backspace while composing still reach X (and SDL programs) as keys.
  Page-side or SDL-side, not this task.

## Seen (lane B, input-composition-lost, 11 December)

The X server (`demos/x11/xsdl/sdl.c`) reads only `SDL_KEYDOWN` scancodes and ignores
`SDL_TEXTINPUT`. X clients therefore get only the characters a US keyboard's keys make. é, emoji,
CJK and an IME's or the phone keyboard's composed text are dropped. This predates phone-controls (its
task says so); it is a gap, not that regression.

## Work

- Map each `SDL_TEXTINPUT` character that no key makes to a keysym, bound for the moment to a spare
  keycode, the way xdotool types any character. Keep the plain key path for keys.
- Test: an X client (xterm or Ghostty on X) receives "aB!é😀xx日本語 ✓" from the page in Chrome and
  Firefox, as sdl2-browser's input probe does: demos/desktop/test/desktop-text-browser.mjs, Ghostty's
  command line, plus the iroha (47 new kana at once).

## Impact

Changing Xsdl rebuilds xorg-server and every image that pins it: the desktop images, the personas and
the SDL/X stack. That is a demo rebuild, not a seed change. Batch it with the next round.

## Closed, 14 December 2026

fix/x-text-input's gate was accepted (every failure a fixed harness limit, since replaced by fix/xonotic-stall; no lost key), and round 11n passed every stage with it (main c9fb364ae).
