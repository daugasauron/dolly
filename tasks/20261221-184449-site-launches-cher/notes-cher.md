# cher's windows and the phone's swipe (feature/landing-cher, work/landing-cher)

## 21 December, 22:15: read, and the design (nothing built: the machine is quiet until round 21g ends)

What is there: cher's desk (demos/cher/desk.mojo) already frames a window (a title bar of 22 pixels,
a border of 2, a close box) unless it is full (bare: asked by `fill 1`, a narrow screen, or the
keys file's `windows full`). The landing sets `windows full` and `fingers off`, the terminal asks
`fill 1`, and a Craft app takes the page (its winit platform holds the display's lease), so on the
landing nothing ever shows a title bar.

Design, cher's alone (no core change):

- Decorations in CSS pixels (the screen's scale): a title bar of 26, three controls and a close at its
  right, drawn through one mask of glyphs (no font). Minimize hides the window (SHOWN 0) until its
  tab is pressed; window toggles maximized (framed, the whole screen beside the bar) and its frame
  before; fullscreen is cher's `full` (bare), left by the bar's control or the leader's f.
- `windows framed` in the keys file: a window that asks to fill opens as a window (two thirds of
  the screen, cascaded) on a wide screen. `desktop TITLE`: such a window is the desktop, bare, under
  every other window of its workspace, never raised: home.
- State (/tmp/cher/state) lists the windows (`window ID WORKSPACE FLAGS TITLE`); commands
  `window ID` (shown, raised and focused; minimized where it already was focused) and `desktop`
  (the shown workspace's windows minimized). The bar (tabs.c) becomes a tab a window.
- A wide screen: a tile's window opens on home's workspace, over home. A phone: as before, a
  workspace each, full.
- The phone's swipe: a finger is input@0's pointer there (contact not 0). A drag that begins
  sideways (before it has gone far up or down) is cher's: the window is told DROPPED (its press let
  go), the shown workspace and its neighbour are drawn moved by the finger's way, and the lift
  settles on the nearer one, or the one its speed points at, in about 200 ms. The neighbour's
  windows are their last frames (cher keeps every window's pixels). No lease involved.
  Cost to know: a drag sideways in a full window on a phone no longer reaches the application.
- Craft apps as windows: their winit platform has two windows (the page's canvas, an X window);
  a third, an aretha window through tina.h, with wgpu's surface read back into the frame file as
  the X path does. Demo-side (demos/craft/platform), a rebuild of each app (about 30 minutes each).

## 21 December, 22:25: handed over (the owner's new setup: Fable plans, Opus executes). No code written, nothing built or measured.

Everything below is from reading; nothing is measured and nothing is ruled out by a run.

### Code paths read

- `demos/cher/desk.mojo`: `Window` (fieldwise, built positionally in `open`), `bare()` (full, popup, the
  bar: no decorations), `frame()`, `open()` (cascade; `fill` asked means full), `manage()` (a late
  `fill 1` makes it full: `asked`), `placed()` (the bar, popups, `place`), `press()` (raise, focus,
  close box, drag), `route()` (all input; RESIZE sets `scale` and makes windows full when the
  screen turns narrow), `draws()` (only `w.workspace == self.workspace`, the bar last), `switch()`.
  TITLE 22, BORDER 2, BOX 14 are comptime device pixels, not scaled: a title bar is 11 CSS pixels on a
  screen of scale 2. Their other users: `titles.mojo` (`relabel`), `test/cher-desk.mojo`.
- `demos/cher/cher.mojo`: the loop (poll, commands by /tmp/cher/command + SIGUSR1 through `act`, records
  through `bindings.take` then `desk.route`, draw when `not covered and not pace.owes() and dirty`,
  `state()` to /tmp/cher/state). `pace.mojo` lets one present fly and one wait: frames go at the
  page's rate. With `fingers off` a finger arrives as input@0's POINTER with `a` (contact) not 0;
  with fingers on, `as_pointer` gives `a = id + 1`: both pass `desk.route`.
- `demos/cher/bindings.mojo` `load()`: where settings (`windows full`, `popup`, `place`) are parsed;
  `settle()` in cher.mojo copies them to the desk.
- The landing: `Dollyfile-landing` keys (`windows full`, `fingers off`), `home.c` (a tile's window
  by `place TITLE N` + `workspace N`, `tiles[i].workspace`, `write_tabs` "N NAME", `reap`),
  `tabs.c` (a tab a workspace from `ui_cher_read`), `ui.c` (`ui_cher_read`, `ui_cher_tell`).
- Who asks to fill: the terminal (`terminal.mojo:73`, title always "terminal", so Python's and the
  shell's windows have one title) and home. whitney's windows (adele, Ladybird) do not: they
  would be framed today but for `windows full`.
- Craft apps: `demos/craft/platform/winit/{event_loop,window,mod}.rs` (the page's leases, or an X
  window through x11-window where DISPLAY is set), `platform/wgpu/mod.rs` (an X window's surface is
  a texture copied to a buffer, read back and put in the window). No aretha path exists.
- Tests to follow: `demos/cher/test/cher-desk.mojo` (native, `mojo run -I ../aretha -I ../tina`, about
  15 s in work/mojo-native: the fast loop for Mojo errors), `cher-browser.mjs` and
  `workspaces-browser.mjs` (build cher in a session from fixtures, `test/managers.mjs`),
  `demos/landing/test/landing.mjs` (`share` reads `__dolly.frame()`, `frameBox`, `shell`).
  `landing-browser.mjs` asserts `2 Terminal` in /tmp/landing/tabs and `shown 2`: both change.

### Title bar: decided

1. Desk fields `title`, `border`, `box` from the scale (24, 1 and 28 CSS pixels; scale 1000 until
   known), recomputed on RESIZE (title masks released and made again, `relabel` set).
2. One mask of five glyphs (minimize, window, restore, fullscreen, close), written once by code,
   each control a `Draw.mask(..., from_x=glyph * box)`; the title's mask draw is narrowed so text
   stops before the controls. Left to right: minimize, window, fullscreen, close. Colours as now
   (ACCENT bar with DARK ink when focused, SHADE with TEXT otherwise).
3. Window gains `minimized`, `maximized`, `restore: Rect`, `desktop`. `shown()` excludes minimized;
   `top()` skips minimized; `raise_window` leaves a desktop window at the bottom; a maximized window
   is not dragged; RESIZE of the screen refits maximized ones (`frame_to(area())`).
4. Settings: `windows framed` (a window asking to fill opens framed at `centre()`, cascaded, on a
   wide screen; both in `open` and in `manage`'s `asked`), `desktop TITLE` (as `popup` is parsed).
5. Actions and commands: `window ID`, `desktop`, `minimize`, `maximize`; state lines
   `window ID WORKSPACE FLAGS TITLE`.
6. Landing: keys `windows framed`, `desktop home`; home.c on a wide screen sends no `place`, and
   keeps a tile's window by its ID read from the state (names file "ID NAME"); tabs.c a tab a
   window, press sends `window ID`; Home's tab sends `workspace 1` and `desktop`; a control at the
   bar's right while the focused window is full sends `fullscreen`.
   These touch the lead's files (home.c, tabs.c, ui.c, landing tests): to agree with feature/landing.
7. Not planned: resizing by a border's drag, hover highlights, double click.

### Swipe: decided

State in Desk (so cher-desk.mojo can test it with a `now` the caller sets): the contact followed
and its press point; taken over when |dx| >= 14 CSS pixels before |dy| passes 12 and |dx| > 2|dy|,
on a narrow screen, more than one workspace, the press not on the bar. On takeover: DROPPED to the
grabbed window, `grabbed = 0`, the slide starts at 0 from that point (no jump). While sliding:
`slide = x - origin` (a third of it where no neighbour is that way), the area damaged, `draws()`
offsets the shown workspace's windows by `slide` and the neighbour's by `slide ± width`. Release:
speed over the last 100 ms of samples; over 400 CSS pixels a second it goes that way, else past
half the width; settle with an ease-out over 120 to 250 ms (`animate()` each loop turn, the loop's
timeout 0 while `settling`), then `switch()`; a press during the settle ends it at once.
Neighbours by `workspaces()` order, no wrap.

### To measure once builds may run (nothing measured yet)

cher prints composing times every 100 frames and `fps` in its state; the page's
`document.documentElement.dataset.frameSequence` against requestAnimationFrame ticks gives frames
shown per display frame and the longest gap, during a swipe and a title bar's drag; phoneContext
and a desktop, Chromium and Firefox. Open question: a whole phone screen damaged every frame
through display@0 on the CPU (the landing's cher draws on the CPU) may not hold the display's rate.

### Needs the core

Nothing found beyond touch-lease-over-cher, which the swipe does not need.

## 21 December, 22:45: written, not built (Opus executor, stream B; machine quiet until about 00:30)

feature/landing merged in (0db88f4e6). Written, checked only by `gcc -fsyntax-only` (the C) and
`node --check` (the tests); no Mojo compiled yet:

- `demos/cher/desk.mojo`: decorations in CSS pixels by the scale (title 24, border 1, a control 28
  wide, glyphs 10 square, drawn by code into one mask: minimize, window, restore, fullscreen,
  close); window states minimized, maximized (restore frame kept), desktop; settings `windows
  framed` and `desktop TITLE`; `show_window` (a taskbar's: minimizes the focused one on a wide
  screen), `show_desktop`; a press on a control acts at once and its release is cher's; a window
  larger than the screen opens maximized (the landing's `run x` sizes Xsdl to the whole screen).
- The swipe, differing from the design above: no DROPPED. With `fingers off` a finger is input@0's
  plain pointer (contact 0: `pushPointer` sets no contact; the notes above were wrong there), so on
  a narrow screen with another workspace any press not on the bar or a popup is held until the
  pointer has gone SLOP (8 CSS px) one way: sideways it is the swipe's and the window never sees the
  press; otherwise the press goes to the window with the record that decided (a tap: with its
  release). The page already sends a finger's press only once it moved 10 CSS px, with the move, so
  nothing waits. The slide is `x - press x` (one to one from the touch point), a third where no
  neighbour is that way; the lift: over FLING (400 CSS px/s) toward the neighbour goes there, else
  past half and not flung back; ease-out cubic whose start speed is the finger's, 120 to 250 ms.
- `cher.mojo`: commands `window ID`, `desktop`, `minimize`, `maximize`; state lines `windows
  framed|full` and `window ID WORKSPACE FLAGS X Y WIDTH HEIGHT TITLE` (the frame added to the
  plan's line: the test and any pager find a window by it); the loop sets the desk's clock and
  animates the settle.
- `demos/landing/cherctl.c`: a tile's window is the first window cher lists after the tile asked
  (ID above the highest then) whose title begins with the tile's; `/tmp/landing/tabs` is now
  `SINCE WORKSPACE TITLE NAME` a line; the handle is the tile's place there. Wide: nothing is
  sent at open (the window opens framed over home); a phone: `place` and `workspace` as before.
- `tabs.c`: a tab a window (home's first, then by ID), lit = focused, minimized quiet; Home sends
  `desktop`, a window's tab `window ID`; a square before the clock while the focused window is full
  (wide) sends `fullscreen`. What a press does where is in `/tmp/landing/bar` (`X WIDTH COMMAND`).
- `keys`: `windows framed`, `desktop home`, leader h and Back are `desktop`, leader m and x.
- Tests: `demos/cher/test/cher-desk.mojo` extended (controls, scale, framed, desktop, swipe by a
  set clock); `cher-browser.mjs` geometry; new `demos/landing/test/windows-browser.mjs`.

For stream A (its files, not edited here):
- `landing-browser.mjs` on a desktop: no workspace per tile any more. `^2 Terminal$` in
  /tmp/landing/tabs becomes a `window` line titled terminal in /tmp/cher/state (or `/ Terminal$/m`
  in /tmp/landing/tabs); `shown 2`, `shown 3`, `workspaces 1 2 3` hold on the phone only; on a
  desktop Python's window is on workspace 1, `shown 1` throughout. The phone's `^2 Terminal$`
  becomes `/ Terminal$/m` too (the file's lines changed).
- `home.c` (optional): a release without a press may follow a swipe only on a phone that was
  dragged by the mouse; nothing to do. home needs no DROPPED handling.
- `Dollyfile-landing-home`: `tabs.1` ("a tab for each workspace") is now a tab for each window;
  on a wide screen `run x` could size Xsdl to two thirds (`LANDING_SIZE`), as cher frames a
  window asking for the screen, instead of opening maximized.
- `README.md` line 20 ("Every window is the whole screen") is the phone's alone now.

## 22 December, 00:20: built and measured

Tree setup (work/landing-cher had no dist): the dist's metadata copied from work/landing; the
snapshots, packs and static sources of the landing's closure hard-linked from it (each is written
only by rename, `scripts/build-system-snapshot.mjs` and `build-source-tar.mjs`; disk was at 25 GB
and the plain copies were 2.3 GB); `.cache/*-source` as `cp -al` (staging wants directories).
`DOLLY_BUILD_IMAGES=landing npm run image` then rebuilds cher-build, landing-home and landing in
about 100 s.

- `demos/cher/test/cher-desk.mojo` natively (work/mojo-native, Mojo 1.2.0): passes, 7 s.
- Found in home.c (stream A's): `read_list` skips every tile, `if (tile_of(made->package) != made)`
  where `made` is not counted yet; `!= NULL` is meant. Patched here locally, never committed.
- The swipe's first browser run: the flick back failed. A debug state line showed the samples
  `4035:433 4068:487 4088:487`: the release 20 ms after the last move, at its point, diluted the
  speed to 1018 px/s under the threshold (400 CSS px/s at scale 2.625 = 1050). Fixed: the speed is
  the moves' (the release is no sample), none where the pointer was still for 40 ms (5a79f6fb3).
- `windows-browser.mjs`: 10/10 in Chromium, 10/10 in Firefox (both contexts each run, 8 to 14 s a
  run, 1-minute load 4 to 8). Measured, headless (test's synthetic input: a move about every 38 ms
  through Chrome's CDP, every 17 ms in Firefox; cher shows a frame for every move in both):
  | context | browser | what | frames per display frame | longest gap |
  | --- | --- | --- | --- | --- |
  | desktop 1280x800 | Chromium | title bar drag, 30 moves | 0.51 to 0.54 (one per move) | 33 to 50 ms |
  | desktop 1280x800 | Firefox | title bar drag | 0.49 to 0.53 (one per move) | 50 ms |
  | phone 1082x1997 (scale 2.625), CPU | Chromium | swipe, 20 moves | 0.44 to 0.46 (one per move) | 67 to 83 ms |
  | same | Chromium | settle (cher's own animation, no input) | 0.74 to 0.85 | 50 ms |
  | phone 412x760 (scale 1) | Firefox | swipe | 0.78 to 0.90 | 33 to 41 ms |
  | same | Firefox | settle | 0.83 to 1.00 | 17 to 33 ms |
  The settle is the measure of cher's own rate: on Chrome's phone context the whole 1082x1997 screen
  composed on the CPU each frame holds about 45 to 50 frames a second here under load 4 to 8.
- `cher-browser.mjs` (geometry updated), Chromium, :149: passes on the GPU window and the CPU.
- Once each, both browsers, :149 under its lock (00:20 to 00:31, load 4 to 6.4): workspaces,
  cher-touch, nest, phone-shell, spaces and cher-browser pass. cher-browser 10x in Chromium was
  stopped at 6/6 passed for the crash below (to be run again on it).

## 22 December, 00:50: the display's largest screen (stream C's find, the coordinator's order)

cher, phone-shell and solo took the page's canvas in device pixels as their screen, uncapped; above
display@0's 4096 by 2304 the kernel refused the size, `Display.frame` ignored that, the frame kept
its old size and the screen was drawn past it ("RuntimeError: unreachable", the entry gone). An
iPhone's 393x852 at scale 3 is 1179x2556. Commit 5c2b74b1d, alone: tina's `fit` (leases.mojo) makes
such a resize the display's largest with width, height and scale times one factor, `Input.read`
applies it to the page's records (cher, phone-shell, solo use it), and `Display.frame` gives no
frame where the size was refused. The commit applies to main, and three-way onto 7d4f98653.
It changes tina's Mojo sources, which the source tars of cher-build, mojo-terminal, whitney, enya and
adele carry: those rebuild with it.

Checked (scratchpad fitcheck.mjs: first frame, the frame's size, page errors, frames 5 s on; load 15
to 17 under the catalog's rebuild):
| image | room | Chromium frame | Firefox frame |
| --- | --- | --- | --- |
| landing | 393x852@3 | 1062x2304, passes | 393x852 (Firefox ignores the scale), passes |
| landing | 1000x2600@1 | 886x2304, passes | 886x2304, passes |
| cher-phone | 393x852@3 | the terminal's 1179x2304 under gpu@0's canvas | 393x817, passes |
| cher-phone | 1000x2600@1 | likewise | 898x2304 (phone-shell's, fitted), passes |
The unfixed landing (work/landing's) at 393x852@3: "host providers closed". cher-phone in headless
Chrome presents on gpu@0 (swiftshader), whose canvas stays white at any size (393x700 too): not
this; its CPU path is Firefox's row. tina's `test/bindings.mojo` checks `fit` natively.
