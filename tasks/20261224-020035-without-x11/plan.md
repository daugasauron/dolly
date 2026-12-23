# Without X11: what is new against task 20261224-020035

Read 24 December 2026, round/0.1.12 at edf841846, its 380 built images and its logs. Nothing was built or run for this. The plan assumes that X11 goes;
when is not decided. The counts come from `x11save.py`, `x11save2.py`, `xbin.py` and `xsize.py` in this folder.

**In short.** For the programs users open, cher itself blocks none. What is missing sits in four drivers: SDL's, GTK 4's, Blender's, and
GTK 3's, which is written but not merged. The largest saving is Qt, not X: 75.5 of the 88 minutes that would go.

**Corrections to the task**
- Wine does not reach X11. It has its own display driver for the page (`winedolly.drv`), and its images stay as they are.
- Ladybird on whitney is not free of Qt while building: it copies one manual page from the Qt Ladybird, so it waits for Qt and that whole browser (audit file A4-ladybird-manual-page).
- For the Craft programs, Godot and Blender no pictures are lost on the clipboard: `x11-window.h` carries text alone today too. It has one window a program too, so Blender loses no second window.

## 1. What reaches X11 today

104 of the 380 images are rebuilt when `x11-libs` changes: X's own, and 86 others, many only because their build stage holds X. 31 programs outside
`demos/x11` and the X desktop have X's client code in the built file. "Tested" is a test of the round that ran without an X server.

| Programs | Through | Other way to the screen in the built program | Tested that way |
|---|---|---|---|
| cyndi, amy-gui, Xonotic, Seven Kingdoms, 0 A.D. | SDL | page and cher window | page yes; cher window no |
| ClassiCube, System Monitor, gpu-window | SDL | page and cher window | cher window no; page: no such test found |
| Godot, its editor (its games run on it) | itself (`x11-window`) | page | page yes, with a graphics card |
| PhotoCraft, GridCraft, WordCraft, DeckCraft, zenity | itself (`x11-window`) | page | page yes, all five, with a graphics card |
| Blender | itself (`x11-window`) | page | page yes |
| Mousepad | GTK 3 | page (`GDK_BACKEND=dolly`) | page yes |
| Emacs, Geany, NetSurf, Evince, Galculator, GPicView, PCManFM, mtPaint | GTK 3 | page, in principle | no: every test starts them on an X server |
| Donna, Ghostty | GTK 4 | page, in principle | no; `gtk4-check` alone is tested on the page |
| Ladybird (Qt), qt-check | Qt | page | yes |
| Ladybird on whitney | build only: no X in the program | cher window | yes |
| xterm, xeyes, xclock, twm, IceWM, dmenu, xdotool, x11-clipboard, fullscreen-bar | X itself | none | - |

`sdl-cher-browser.mjs` proves SDL's driver in a cher window with one program, imgui-demo. No SDL program that users know was tested there.

## 2. Three groups

**A. Leaves by a build switch (link `sdl2` for `sdl2-x11`): 8 programs.** cyndi, amy-gui, System Monitor, ClassiCube, Seven Kingdoms, 0 A.D., Xonotic, gpu-window.
All eight already contain the cher window. But without the next point they get worse than on X: no copy and paste with other programs, and
the arrow in place of their cursor. So the switch and SDL's mend (20261224-021912) belong in one round.

**B. Needs work.**

| Programs | What is missing | Size |
|---|---|---|
| Godot, its editor, zenity, 4 Craft | a merge: window, cursor and text clipboard are written on `swarm/without-x`. The Craft programs were never built with it | done but for tests: 726 lines added, 493 removed |
| Mousepad, Evince, Emacs, Galculator, Geany, NetSurf | a merge: GDK 3's cher window is on the same branch. The last three were never tried | done but for tests: 919 lines added, Emacs apart |
| GPicView, PCManFM, mtPaint | beyond that merge: their own source calls X directly (A4-gtk-programs-that-call-x) | small: a few places each |
| Donna, Ghostty | GDK 4 has no cher window (A4-gtk4-has-no-window) | middle: GDK 3's took about 900 lines |
| Blender | GHOST opens no cher window: title, size, cursor, clipboard as Godot's driver has them | middle: Godot's file is the pattern; 69 minutes a build |

**C. Cannot leave.** Each goes, with this lost:
- xterm: nothing, the Mojo terminal and `run term` do it. xeyes, xclock, twm: demonstrations, run by no test.
- IceWM, dmenu, fullscreen-bar, wallpaper, x11-clipboard, `desktop`: cher, its launcher and tabs do the same work. Lost: IceWM's themes and menus, and the desktop as people know it.
- xdotool and `pi-desktop`: `cherctl` lists, opens, looks, clicks and types. Lost: scripts written for xdotool.
- Ladybird on Qt, qtbase, qt-check: Ladybird on whitney replaces the first. Lost: that Qt programs can be built in Dolly at all.
- `x11-libs`: users can no longer compile a program written for Xlib. No package outside the ones above needs it. This is the one loss with no substitute.

## 3. What is missing, each once, most programs first

| | Missing | Programs | Blocks or worsens | Task |
|---|---|---|---|---|
| 1 | GDK 3's cher window, merged | 9 (all GTK 3) | blocks | branch `swarm/without-x` |
| 2 | A frame drawn on the graphics card reaches the window without being read back | 10 (Xonotic, gpu-window, Godot and editor, Blender, 4 Craft, zenity) | worsens: about 10 ms a frame at 1920x1080, computed | 20261224-021909 |
| 3 | SDL's cursor and clipboard in a window | 8 | worsens | 20261224-021912 |
| 4 | SDL and the Craft programs at the screen's scale | 8 and 4 | worsens, half size on a sharp screen | 20261223-145500 |
| 5 | Three GTK programs that call X directly | 3 | blocks | A4-gtk-programs-that-call-x (new) |
| 6 | GDK 4's cher window | 2 | blocks | A4-gtk4-has-no-window (new) |
| 7 | Blender's cher window | 1 | blocks | without-x11, step 3 |
| 8 | A window names its parent, so that a menu can leave it | 0 | frees none; nicer dialogs. A change of the core | without-x11 |
| 9 | Pictures on the clipboard | 0 | mtPaint and Evince may lose it between GTK programs; not checked | without-x11 |
| 10 | Where text is typed (input method, phone keyboard) | 0 | the same today on X | without-x11 |

Only 8, 9 and 10 touch cher's contract, and none of them frees a program. **So X11 can go without a change of the core.** Item 1 comes first as it
blocks and frees most; 2 and 3 decide whether users notice a loss.

## 4. What it saves

| | Packages | Minutes of building (sum) | MB stored |
|---|---|---|---|
| X's own (`demos/x11`) | 19 | 7 | 19 |
| The X desktop with pi-desktop | 7 | 3 | 28 |
| SDL's X build | 2 | 2 | 2 |
| Qt and Ladybird on Qt | 3 | 75 | 37 |
| **Together** | **31** | **88 of 1,563** | **87 of 9,625** |

- **Clock.** 88 minutes of sum are about 20 of a round's 380 (at its ratio of 4.1; a guess). The longest chain, Lean's 219 minutes, does not get shorter.
- **Tests.** The tests that need X, Qt or the X desktop took 17 of 105 minutes. Those that move to cher stay, so the saving is less.
- **In the programs.** X's client code is 0.9 MB in each, 0.5 MB packed (Godot and zenity built both ways). For 31 programs that is about 15 MB packed (computed).
- **First opening on cher.** A GTK 3 program fetches 3 MB less by its tile's own figures, 10 for 13.
- **Lines.** `demos/x11` 4,531, `demos/desktop` 5,974 (its amy-gui and System Monitor stay), `demos/qt` 2,243.
- **Patches.** Gone whole: `xorg-server-xsdl.patch`, `icewm-dolly.patch`, `qtbase-dolly.patch`. About 17 others name X in a line or two and get shorter.

**What it costs once.** `x11-libs` stands under 497 minutes of building, `gtk-build` with `libepoxy` under 278, the Craft programs under 142. Taking X out in four
steps would build most of that several times. Recommended: merge and test on branches, then take everything out in one round that rebuilds these anyway.

**Order.** 1. Merge items 1 and 3 with the SDL switch, and give users the choice of X no longer. 2. Items 5, 6, 7. 3. Remove `desktop`, Qt and `demos/x11`, and GTK's X backend. Item 2
can come at any time, before step 1 if a game's speed matters.
