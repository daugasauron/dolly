# desktop: demos/{desktop,x11,gtk,gtk-apps,qt,wine,donna,sdl2}

"Before" and "expected" are the round's seconds and the estimate made without a browser. "Measured" is 22 December, each run alone
(two to three files at once beside image builds, load 20 to 44); no run failed. Rows with "-" were removed, merged or not changed.

| file | s before | claim | verdict | what changed | s expected | measured s (mean, max; passes) |
| --- | --- | --- | --- | --- | --- |---|
| desktop/desktop-xonotic (gpu) | 1696 | Xonotic plays in an X window and fullscreen | REMOVE | Time went to a 3 min match and two whole benchmark replays per browser, whose length is the machine's speed (79,046 frames at 18 to 67 fps). Read-back into X, SHOW fullscreen: desktop-gpu-window. Capture, close, press after a long turn: desktop-airtime. The game: xonotic/xonotic-browser | 0 | - |
| desktop/desktop-zero-ad (gpu) | 472 | 0 A.D. in an X window | REMOVE | 24 looks 5 s apart per browser. Same path as gpu-window (SDL x11 over libdolly-gpu); the game: zero-ad/0ad-graphics | 0 | - |
| desktop/desktop-clipboard (gpu) | 363 | the clipboard crosses between X and the browser both ways; held and typed keys arrive once | FASTER | WordCraft and DeckCraft parts gone (same x11-window clipboard as GridCraft); the two XTest cases in Chrome only | 190 | 218, 269; 11 of 11 |
| desktop/desktop-games (gpu) | 161 | SDL's relative mouse in X: capture, turn, fullscreen while captured, Escape, close | FASTER, leaves the GPU stage | It never opened a GPU window (headless demoTest). One start of ClassiCube, Chrome; Seven Kingdoms, the second start and four 5 s frame counts gone | 40 (suites) | 34, 35; 10 of 10 |
| desktop/desktop-gpu-window (gpu) | 120 | gpu@0 read back into X; SHOW fullscreen; the bar over it; close | FASTER | Fixed frame-rate waits and the 10 s run alone on the page gone (printed, never judged) | 75 | 77, 89; 11 of 11 |
| desktop/desktop-blender (gpu) | 95 | Blender draws in X, again at a new size, closes | MERGE into desktop-category-apps | its first app; fullscreen in place of maximize; one browser | 0 | - |
| desktop/desktop-donna-wine (gpu) | 91 | a click reaches the nested Wine | MERGE into desktop-donna | | 0 | - |
| desktop/desktop-donna (gpu) | 80 | Donna opens, a nested session answers | FASTER, leaves the GPU stage | One boot for both, from Ghostty, Chrome (it was headless already) | 80 (suites) | 117, 131; 10 of 10 |
| desktop/desktop-airtime (gpu) | 78 | a GPU game takes pointer and focus at a click, turns, keeps them after a long turn, gives them back | KEEP | Both browsers: pointer lock is theirs, and this is now the only GPU game on X | 78 | 93, 96; 3 of 3 |
| desktop/desktop-category-apps (gpu) | 69 | the GPU applications open from amy-gui | FASTER | GPU only now; five apps, only the first fullscreen; each must show contents, which was not checked before | 75 | 117, 128; 13 of 13 |
| desktop/desktop-focus-keys (gpu) | 57 | keys typed straight after a focus click are not lost | MERGE into desktop-text | same five rounds; the 10 s sleep is a wait for the window | 0 | - |
| desktop/desktop-category-apps (suites) | 455 | the GTK applications open from amy-gui | MOVED to gtk-apps/gtk-apps-browser (new) | Chrome; the shared loop is desktop/test/amy-apps.mjs. nvim, python, cyndi, ocaml gone (tmux stands for terminal programs); mousepad and pcmanfm are desktop-browser's; fullscreen once | 100 | 93, 99; 10 of 10 (gtk-apps-browser) |
| desktop/desktop-browser | 356 | the desktop starts, its keys, Ladybird, amy-gui, clipboard, launcher | FASTER | Gone: Ladybird's three other starts, zoom, back/forward, bookmarks; Ghostty's font size and scrolling, its Ctrl+Insert (clipboard has it); second Ghostty (text has it); amy-gui's filter; the menu walked by keys; Ctrl+Alt+N, workspaces 2 and 3, title maximize/minimize buttons, taskbar's Mousepad. In: System Monitor | 170 | 168, 175; 10 of 10 |
| desktop/system-monitor | 89 | the Programs meter follows the kernel's memory | MERGE into desktop-browser | with Ladybird against without it, at the start; no 30 s sleep | 0 | - |
| desktop/desktop-packages | 106 | amy-gui installs and opens Pi and ClassiCube | REMOVE | ClassiCube: desktop-games; Pi on the desktop: pi/pi-desktop; install and open: gtk-apps. Lost: amy-gui's c and a keys | 0 | - |
| desktop/desktop-window | 87 | the resize border, drags, AltGr+W | FASTER | 3 of 8 sides, 4 of 8 depths, 2 of 6 drags (one symmetric theme); takes fullscreen's note, bar, chord | 75 | 73, 102; 10 of 10 |
| desktop/desktop-fullscreen | 81 | the note, the bar, the chord | MERGE into desktop-window | on Ghostty; frame rates (never judged) gone | 0 | - |
| desktop/desktop-phone | 36 | two-finger zoom and pan, long press, the phone's keyboard in X | KEEP | docs/development.md names it for input changes | 36 | - |
| desktop/desktop-text | 28 | text beyond a US keyboard reaches X | KEEP | plus focus-keys | 55 | 54, 72; 10 of 10 |
| desktop/amy-gui-alone | 21 | amy-gui draws without X | FASTER | Chrome only | 10 | 13, 18; 10 of 10 |
| wine/wine-browser | 249 | Wine's desktop and programs | FASTER | Firefox runs only the first session (display, pointer, keys). Gone: the site:/ and file manager session, GIMP's second run, the error page read through Notepad, the emulator's benchmark, the program started again from a new shortcut and a copy | 140 | 120, 134; 10 of 10 |
| gtk/gtk4-standalone | 39 | GDK 4's dolly backend | FASTER | Chrome only | 18 | 22, 24; 10 of 10 |
| gtk-apps/gtk-standalone | 27 | GDK 3's dolly backend | FASTER | Chrome only | 13 | 15, 19; 10 of 10 |
| qt/qt-browser | 27 | Qt's dolly platform | FASTER | Chrome only | 13 | 17, 18; 10 of 10 |
| sdl2/sdl2-audio | 31 | SDL's audio driver | FASTER | Chrome only; test/audio-browser has audio@0 in both | 12 | 18, 21; 10 of 10 |
| sdl2/sdl2-both | 26 | one SDL build on the page and in X | FASTER | Chrome only | 11 | 18, 19; 10 of 10 |
| sdl2/imgui | 25 | the imgui-sdl2 package draws | FASTER | Chrome only | 10 | 14, 16; 10 of 10 |
| sdl2/sdl2 | 23 | text, keys, blur through SDL | KEEP | both browsers: key events differ | 23 | - |
| sdl2, x11, gtk, donna amy-browser | 37, 18, 13, 10 | each package installs alone | KEEP | the package check needs them; see below | 78 | - |
| gtk-apps/gtk-apps-latency.mjs | not run | prints latencies | REMOVE | 248 lines, only old tasks name it | - | - |

Totals: GPU stage 3282 s to about 418 s expected, 505 measured. Suites 1784 s to about 884 s
expected, 913 measured (unmeasured KEEP files counted as expected). 1575 fewer lines in tracked files
(two new files add about 85).

## For the coordinator: demos/run-browser-tests.mjs
- `display`: remove desktop-blender, -donna, -donna-wine, -focus-keys, -games, -xonotic,
  -zero-ad. desktop-category-apps: "a GPU window on a hardware adapter, in Chrome".
- `withoutDisplayToo`: remove desktop-category-apps.
- `longest`: remove desktop-category-apps; add gtk-apps/test/gtk-apps-browser.mjs beside wine and desktop-browser.
- `longestDisplay`: remove desktop-xonotic and desktop-zero-ad; keep desktop-clipboard, lower.
- The comment on `quiet` names desktop-xonotic and desktop-zero-ad as the neighbours that starved godot-flyover.

## Outside my files
- test/amy-sessions.mjs `amyCases`: installing and compiling is the same in both browsers. In Chrome alone it halves every
  demo's amy-browser (here 78 to about 32 s).
- demos/wine/README.md:152 says GIMP starts again; demos/donna/README.md:31 gives Firefox's time, measured from the tile.
- The GTK apps' new file must be committed with the package check: without it six packages are unnamed.

## Margins measured
- desktop-category-apps: colours in the window left of amy-gui. An empty window has 104 at most, the plainest drawn one 177 (Blender;
  PhotoCraft 599, GridCraft 540, DeckCraft 1156, WordCraft 1739); the test needs more than 140. The first check (10,000 pixels and
  150 colours over the whole screen) passed on an empty Blender window, so it was replaced.
- desktop-clipboard: a held key gives 32,956 to 42,560 pixels of the right colour and at most 70 of the wrong; it needs 500.
- desktop-browser: the Programs meter has 2430 to 2470 accent pixels with Ladybird and 1790 to 1810 without: 620 at least; it needs 200.
- desktop-games: ClassiCube turns 35 to 48 pixels; 12 to 60 are allowed. The window centre written down (805,450) held ten times.
- desktop-donna: Donna starts twice in one desktop, ten times of ten.

## Not proved any more
- Xonotic, 0 A.D. and Seven Kingdoms on the X desktop at all; Blender on X in Firefox;
  NetSurf's site:/ scheme and Wine's file manager.
