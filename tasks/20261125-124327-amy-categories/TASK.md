# The desktop's package manager by category with icons (Media, Games, Programming, Tools, ...), the full list and search kept; icons only in the desktop image

- STATUS: CLOSED
- PRIORITY: 235
- TAGS: feature,desktop,amy,owner,0.1.9

The owner (2026-11-25): "make the package manager in that image more visual (but keep the full
list/search stuff as well somewhere). I want some categories with icons (only keep these icons in
the desktop image, shouldn't leak), for example; Media: photocraft, godot, blender. Games: xonotic,
0AD. Programming: go, mojo, python, etc. Tools: emacs, neovim, etc." Only applications that work
nicely in X on the desktop's screen are listed by category. And: "of course it should be able to
install pi agent!" (the `pi` package): Pi installs from the category view and opens in a Ghostty
window. Goal: `20261125-124327-release-goal`.

## Done when

- amy-gui (`demos/desktop/amy-gui`) opens on a view of categories, each a row of applications with
  their icons; one installs, opens and removes from there; the full list and its search stay one
  click away.
- The categories and icons are a package only the desktop image installs. amy's index and every
  other image are unchanged.
- Every application listed by category was opened on the desktop in Chromium and Firefox, in a
  window and fullscreen (`20261125-124327-fullscreen`); one that doesn't work nicely is left out,
  with what fails recorded here.
- A browser test of the category view in both browsers, Pi's install and start among its steps.

## Work (desktop agent, 2026-11-25 night, feature/ladybird-desktop)

- **The view.** amy-gui (`demos/desktop/amy-gui`) opens on the categories when the
  `amy-categories` package is installed; otherwise it shows the full list as before (the
  amy-gui image alone).
  - Each category is a row of tiles: the project's icon, or the name's first letter where it has
    none; the name, in the accent when installed; install, or open and remove.
  - An install from the view opens the program once amy lists it installed.
  - The "all packages" tab is the full list with its search and filters, as it was.
- **`amy-categories`** (`demos/desktop/Dollyfile-amy-categories`) is a package only the desktop
  installs, so amy's index and other images are unchanged.
  - It holds `/usr/share/amy-categories/categories` ("Name: PACKAGE PACKAGE:COMMAND ..."). A
    package with a command opens in Ghostty running it; an empty command opens a shell; one
    without a command opens its desktop entry.
  - Icons are each project's own PNG, from its pinned source (`prepare-sources.sh`): Ladybird,
    Emacs, Mousepad, Neovim, galculator, Go's gopher. Licences are in `upstreams.json` and the
    package's NOTICE. amy-gui reads them with stb_image, the header the core stages for Ghostty.
  - Categories: Agents (pi, codex), Games (classicube-game, seven-kingdoms), Internet (ladybird,
    netsurf), Tools (emacs-gtk, nvim, mousepad, geany, tmux), Programming (python, go, mojo, rust,
    zig-llvm, lean, ocaml), Media (mtpaint, gpicview), Office (evince, galculator), System
    (pcmanfm). A package the site's index lacks is not shown.
- **Pi:** the first tile. Its install opens `ghostty -e pi`.
  - `demos/desktop/test/desktop-packages-browser.mjs` covers the categories, the full list one
    click away and back, then Pi's install from its tile, to Pi's first screen (its logo and its
    no-model warning). No model is called.
  - Passes in Chromium (Pi at its first screen 11.6 s after the press) and Firefox (21.1 s).
  - `desktop-browser.mjs` now clicks "all packages" before its list steps, and passes in both.
- **Left out:** PhotoCraft, Godot, Blender, Xonotic and 0 A.D. until their gpu@0 frames reach an X
  window (`20261125-125759-gl-on-x`). All are in now (below, 2026-11-26).
- **Not yet checked one by one in a window and fullscreen:**
  - The GTK applications: `desktop-category-apps-browser.mjs` is written. NetSurf's and
    emacs-gtk's images were not rebuilt in this tree before the disk floor stopped the builds.
  - The terminal programs, which open in Ghostty. Ghostty's window and fullscreen are covered
    by the desktop's tests.

## The owner tried it (2026-11-25, 23:50, desktop at bc0c17eeb served on 9069)

"Ok it's great. I want icons for stuff. Classicube is completely broken from the package manager
on the desktop. I like the package app now but I don't like the install/open/remove buttons (one
row if not installed, 2 when it is), so fix that design."

- Every tile gets a real icon: the project's own where it has one (licence recorded), otherwise
  one drawn in the desktop's look. No first-letter tiles.
- ClassiCube from its tile: reproduce the owner's steps in both browsers, fix, test.
- A tile keeps one size and one row of actions in every state: one primary action (Install, then
  Open) and Remove beside it on the same row once installed; an install in progress shows in
  place of the button.

The owner (2026-11-25, 23:55): "I want to add donna to the desktop package manager." Donna's tile
(its own icon, `donna.svg`) installs the `donna` package and opens `donna run default`: a GTK window
with a nested Dolly session. Tested from the tile on the desktop in both browsers, to the nested
shell's `echo $((6*7))` printing 42, as `demos/donna/test/donna-browser.mjs` does on x11-desktop.

## The owner, 26 November 08:10: everything that works, as a tile

"Also for desktop agent, I want to add all these things to the package manager. Currently godot
works nicely but it's not a package with an icon." (The desktop on 9069 is `21500c1e2`, from before
the Godot and Lantern Drift tiles of `3a1503256`.) So every program that works on the desktop gets
a tile with its icon: Godot's editor and the Godot games (Lantern Drift, Voxel Flyover, Voxel Planet,
Truck Town, Dodge the Creeps and the rest that run on X), PhotoCraft, Blender once its window reaches
X, Xonotic and 0 A.D. (kept: the frame-rate rule is dropped, true fullscreen makes them fast), Donna,
and the terminal programs. One that does not work is named here with why.

## The owner, 26 November 12:40: Donna's icon

"the icon for donna is awful. Looks like a simpsons character. I like the profile and color scheme
but the contours are not nice make it cooler." A first redraw (Donna `cce90e6`, smooth hair with
strands): "Still looks horrible. Make it more minimalistic". Redrawn in Donna's checkout, `124c9c6`
(`dolly/donna.svg`): the same yellow on dark, one silhouette of the singer's head tilted up, hair
swept back, and the microphone; no inner lines. The owner: "This one is ok", "But add a hand holding the mic": `76969f8`, a fist on the handle with finger lines: "That hand is awful try again"; `2b2f17f`, a fist part of the silhouette: "Still shit. Make it more womanly, and it should hond the mic at an anglenot just go straight up at it"; `ba98059`, the microphone tilted toward her mouth in a slim hand on a slender forearm: "Still awfull. Just go with minimal.svg without the hand for now"; `04bd905`, the silhouette of `124c9c6` again. At the
seed-round cut: the desktop's prepare copies it into the tile (amy-categories' pin follows), and
`DOLLY_DONNA_COMMIT` moves to `04bd905` so the donna package's own entry shows it too (that takes
Donna's `4948778`, the session's time zone, with it). Done when the tile shows it in amy-gui
(nanosvg) in both browsers.

The tile's copy drifts: `demos/desktop/prepare-sources.sh` copies `dolly/donna.svg` from Donna's
working tree, so a desktop build picks up whatever is there (port/ladybird `43adc183a` pinned a draft
made during the redraws). Donna's own archive is made from the working tree too (`dolly/build.py`
reads no commit), so both stay as they are: `DOLLY_DONNA_COMMIT` is `04bd905` for the seed round,
and Donna's checkout is clean at that commit when the round prepares its sources.

### Done (desktop agent, 2026-11-26 night)

- **ClassiCube was broken from anywhere, not only its tile.** Reproduced on 9069 and in this tree:
  every block drew white under red "cannot open texpacks/default.zip" errors.
  - Two faults. `classicube-game` left its textures out of the package: the COPY'd
    `/usr/share/classicube` had no FOLDER line. And the game looks for them in the directory it
    starts in, which a change to its platform layer had not managed to set. That change is
    removed.
  - Now `/usr/bin/classicube` is a Slop script that runs the game in `/usr/share/classicube`.
  - `desktop-games-browser.mjs` had passed with the errors on screen. The category test now
    fails on the errors' red.
- **Icons on every tile**, each the project's own, its licence in `demos/desktop/upstreams.json`
  and the package's NOTICE:
  - From pinned archives: Ladybird, NetSurf (its XPM), Emacs, Neovim, Mousepad, Geany (SVG),
    Go, Lean, ClassiCube, Seven Kingdoms, mtPaint, GPicView, Evince (SVG), galculator.
  - PCManFM: Adwaita's legacy system-file-manager, as the desktop's launcher shows it.
  - From the projects' repositories at a commit (`demos/desktop/source-pins.sh`): Python, tmux
    (SVG), Zig (SVG, ziglang/logo, CC BY-SA 4.0), Rust (its 32 px favicon, since rustdoc's SVG
    logo uses `<use>` and a mask, which nanosvg cannot draw), Mojo, OCaml (ocaml.org's SVG, its
    style sheet's rules inlined at staging, since nanosvg reads no style sheet).
  - Donna: `dolly/donna.svg` of its checkout, as its sources are staged.
  - Drawn: Pi's logo from its own 4x4 grid (`pi-logo.ts`); Codex's `>_` prompt in the
    desktop's colours, since Codex's sources hold no logo.
  - amy-gui reads PNG (stb_image), SVG (nanosvg, pinned) and XPM (a small reader in
    `amy-gui-io.c`), and draws each in a 64 px square with its shape kept.
- **One tile size, one row of actions:** install; or open with remove beside it once installed.
  While amy works on a tile's package, "installing" or "removing" stands in their place.
- **Names:** tiles show the program's name (ClassiCube, Seven Kingdoms, Donna). The list file is a
  category name on a line, then "PACKAGE | Name" or "PACKAGE | Name | COMMAND" lines.
- **Donna** (owner, 2026-11-25): its tile is under System and opens its desktop entry
  (`donna run default`). Its test, `demos/desktop/test/desktop-donna-browser.mjs` (install from
  the tile, open, `echo $((6*7))` shows 42), was not run here. The donna image needs the 9 GB
  build, and integrate-018's donna was built from other gtk-build and cargo pins, so it could
  not be adopted. The round runs it. Its tile's place after scrolling to the end is computed,
  not measured.
- **Godot and Lantern Drift** (2026-11-26): both run on the IceWM desktop through x11-window's
  read-back present (`20261125-125759-gl-on-x`). Godot's editor is in Media and Lantern Drift in
  Games, each with its icon (Godot's misc/logo/icon.png; Lantern Drift's own icon.svg). A tile's
  command written "!COMMAND" starts the program by itself, without a terminal.
  Checked on real adapters (`build/ladybird-desktop-evidence/bin/godot-tile.mjs` of that branch):
  Lantern Drift opens from its tile's install 4 s after the press and runs at 40 (Chrome) and
  51.5 (Firefox) frames a second. `godot-editor` alone, what Godot's tile runs, shows its
  Project Manager 34 s after the command in both browsers.
- **The GTK applications one by one** (`desktop-category-apps-browser.mjs`, committed not yet passing,
  handed to the core-fixes agent 2026-11-26): NetSurf
  and Geany opened, went fullscreen and back, and closed in one run. mtPaint opens its settings
  toolbar as a second window, so IceWM's close needs pressing twice. Runs were flaky (a Ghostty
  that did not open, Geany that did not close once), so the test is left for the next round.

### The category apps one by one (core-fixes agent, 2026-11-26 morning, `fix/category-apps`)

`demos/desktop/test/desktop-category-apps-browser.mjs` opens each windowed application the category view
lists from its tile, one at a time, in Chromium and Firefox:
- amy-gui maximized by its title bar's button; a tile's place computed from the categories file and
  the catalog as amy-gui lays them out (148 pixels a column, 156 a row; the first five rows at the
  top, the last five scrolled to the end). Its install opens the program, as the owner does it.
- The taskbar's window list (a button 312 pixels wide each, the focused one's name in the accent)
  says when the program's windows are there, which has the focus, and when they are gone; the next
  program starts only when amy-gui is alone again. The WIP's pixel returns raced the next window.
- Fullscreen with Ctrl+Alt+Shift+F and back: the taskbar's names and clock gone, then back (the names
  alone mislead: galculator's fullscreen menu is in the accent where they were).
- Closed with Ctrl+Alt+W while a program window has the focus, until amy-gui is alone. mtPaint's
  main window ends its settings toolbar with it.
- Ctrl+Alt+P pressed before IceWM has taken its keys was lost twice in Firefox; it is pressed again
  while the window list stays empty.

- mtPaint's toolbar leaves the window list a moment after its main window: the close does not wait
  for it to take the focus (it failed 3 runs of 6 before).

Passed three times in each browser on the desktop rebuilt without Emacs's tile, run one after
another (`build/category-evidence/logs/three-each.log`): 4 to 9 minutes a run, a program's window
1 to 51 s after its tile's press, the install included (Python's the longest).

Kept, each opened, fullscreen and closed in both browsers: NetSurf, Neovim, Mousepad, Geany, tmux,
Python, OCaml, mtPaint, GPicView, Evince, Galculator, PCManFM. Seen on the screenshots:
- mtPaint opens its settings toolbar as a window of its own, over its main window's menu bar.
- GPicView's fullscreen is its own, black without its toolbar: with no picture, a black screen.
- Each GTK program fills the screen at fullscreen (galculator's buttons, Geany's editor, NetSurf's
  page); Ghostty's programs too (tmux's status line at the bottom).

Dropped: **Emacs** (`emacs-gtk`). From its tile its window shows and then closes by itself, about one
launch in six: Chromium 1 of 7, Firefox 2 of 8 (logs `build/category-evidence/logs/emacs-*`). Started
from Ghostty's shell (`emacs-gtk 2> FILE`) it stayed 40 s three times out of three, ended with
status 0 at Ctrl+Alt+W and wrote nothing to stderr, so the cause is in how it starts from amy-gui
(its desktop entry's `emacs-gtk %F`, field codes dropped, spawned by amy-gui with amy-gui's
descriptors); the page's terminal shows no output for it (`bin/emacs-probe.mjs`). Its tile, icon and licence
records are gone until that is found. (Its image had never been built on this branch: its pin
named a source no staging here makes, `f5f551954`.)

Not opened here: Go, Mojo, Rust, Zig and Lean, whose tiles open a shell in Ghostty after installs of
hundreds of MB each; Codex; Donna, whose source this branch does not stage (no `donna` image here);
Ladybird, ClassiCube, Seven Kingdoms, Lantern Drift, Godot and Pi, which have tests of their own.

### Emacs's window that closes (2026-11-26, morning, one probe; the work then paused)

`build/category-evidence/bin/emacs-launches.mjs` launches Emacs again and again from Ghostty's shell
and from its tile (the session's categories file replaced with one whose first tile is Emacs), and
saves the session's `/tmp/icewm.log`, where a program amy-gui starts writes its stderr (IceWM's).
- From the shell: 12 launches of 12 stayed (two runs, Chromium); `emacs exit 0` each time.
- From the tile: 1 of 15 closed at once (Chromium). Its stderr, in IceWM's log:
  `Xlib: extension "RANDR" missing on display ":0".` / `Connection lost to X server ':0'` /
  `When compiled with GTK, Emacs cannot recover from X disconnects.` So Emacs does not crash: its
  X connection is lost right after its window maps, and GTK's Emacs exits on that.
- An earlier run of the probe that saw every second launch go was Pi's tile, not Emacs's (the
  session had no curl to replace the categories file), and a button whose name is two letters
  ("pi") was not counted; the probe counts a window by its button's icon too now.

Not yet known: whether Xsdl closed the connection (its log is the page's terminal, which the probe
does not read) and why from the tile only. The tile's Emacs differs from the shell's in its parent
(amy-gui, with its descriptors, stdin the page's terminal, stderr IceWM's log) and in the load on
the X server (amy-gui maximized, drawing, beside it). Next: Emacs from the shell while amy-gui is
open and maximized, which separates the load from the spawn.

Then (2026-11-26, 08:00): Emacs from Ghostty's shell **with the package manager open and maximized
behind it** (`build/category-evidence/bin/emacs-loaded.mjs`, Chromium): 1 launch of 15 lost its
connection, the same lines, then `Fatal error 6: Aborted` and `emacs exit 134`
(`build/category-evidence/logs/emacs-loaded-shell.err`). So the tile's spawn is ruled out: what
matters is the package manager's window on the server beside Emacs's start (without it the shell's
launches stayed 12 of 12).

**The cause (2026-11-26, afternoon): Emacs's own libc, not the X server.** The process kernel answers
a call with `EINTR` while a signal is pending, and the libc passed that on from a read or write of a
non-blocking descriptor when the handler has no `SA_RESTART`, which Linux never does. An interactive
Emacs installs its handlers so (SIGALRM's for its timers), and libxcb shuts its connection on a
`writev` that fails with anything but `EAGAIN`: `Connection lost to X server`. The X server's
handlers are restartable or for signals it does not get, so it drops no client this way. Measured
with a small program (non-blocking `writev` and `read` under a millisecond SIGALRM): every alarm made
one call fail, in both browsers; with the fix none does. Two more runs of `emacs-loaded.mjs` before
the fix: the fifth launch exited before its window showed; then 15 of 15 stayed. So about 2 starts
of 35 fail. The fix and its record are in
`20261126-123229-nonblocking-eintr` (`fix/core-0.1.9-mmap`, a seed change). Emacs's tile comes back
once a seed with it passes the 15 launches of `emacs-loaded.mjs` in both browsers.

**amy-gui draws nothing while nothing changes.** It waits for an event (`SDL_WaitEventTimeout`, a
second at most), draws a few frames after each, and does not send the server a frame like the one
its window shows. Measured (`build/category-evidence/bin/amy-idle.mjs`), frames the page presented
in 20 s with nothing happening, and the browser's CPU seconds:
- Chromium: the desktop alone 0 frames and 1.1 s; amy-gui open 0 and 1.2 s; maximized 0 and 1.1 s.
- Firefox: the desktop alone 0 frames and 1.0 s; amy-gui open 0 and 1.1 s; maximized 0 and 1.0 s.

So it needs no change.

- **Every program that works on the desktop has a tile** (the owner, 2026-11-26: "I want to add
  all these things to the package manager"):
  - Games: Voxel Flyover, Truck Town, Dodge the Creeps and Airtime: Foundry, beside ClassiCube,
    Seven Kingdoms, Lantern Drift, Xonotic and 0 A.D.
  - Media: Blender and PhotoCraft, beside Godot.
  - Each icon is the project's own:
    - Truck Town's and Dodge the Creeps': the demo projects ship WebP, which amy-gui does not
      draw, so the same icons are taken as PNG from godot-demo-projects at 4bbf041, the commit
      before upstream converted them (#885).
    - Voxel Flyover had none, so the project gets one: a planet of blocks with a flight path
      (its icon.svg, the project's config/icon).
    - PhotoCraft's is its 128-pixel PNG; Blender's is its release's SVG.
  - Xonotic and 0 A.D. stay in: the integrator dropped the 20 fps rule, since true fullscreen
    (`20261125-124327-fullscreen`) will make them fast.
  - The tiles show with their icons, Games now in two rows, in Chromium and Firefox. Opening each
    from its tile waits for packages that match: Godot's, PhotoCraft's and Blender's are stale in
    the desktop agent's tree after gpu.h's change, and the round rebuilds them.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): amy-gui's tiles by category with icons, the list and search kept; `desktop-category-apps-browser` passed in the round, both browsers.
