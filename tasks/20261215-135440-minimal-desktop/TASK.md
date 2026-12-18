# The minimal desktop: a window is pixels, events and a size; everything else is a manager's policy or a convention

- STATUS: CLOSED
- PRIORITY: 600
- TAGS: design,desktop,display,window-system,mojo,aretha

## State (16 December 2026, 22:03)

The design audit below stands as the contract's reasoning (v0, the eight changes, the owner's
questions). What it calls "Where things live" is replaced by the owner's decisions of 16 December,
in `tasks/20261216-124202-modular-host-modules` (Names): the window system is the host module
aretha@0 (`host/aretha/`, no longer `kernel/windows.c`), its protocol is one header
(`<dolly/aretha.h>`), the bindings every program needs are tina (C and Mojo), whitney is what apps
draw with and cher is the managers. The code since the audit (the Mojo managers, tina, whitney,
spaces, `surface HANDLE`) is on round/seed-10 and feature/cher-day. Still open here: the owner's
Q1 to Q8, and the contract written into docs/display.md, which
`tasks/20261216-125756-aretha-module` starts (it adds `/dev/win/space`). The full document is
`work/desktop-design-2026-12-15.md` on the machine that wrote it.

## The owner (15 December 2026)

"I want to rethink what a desktop is from the beginning. A lot of stuff I feel is bloat and adds
unnecessary complexity. ... The question is 'what is a taskbar' 'dialog' etc. Drag and drop feels
like something I just don't want, but copy paste is essential." Then: "a home button, a taskbar etc
is just a program that gets rendered. Then whatever window manager will handle that. It has no
business in the kernel. ... One of the main points is that the same code can be used across devices
(phone/PC/other?)." On Mojo: "I really believe in Mojo, and having a reusable mojo library."

More of the owner's, on the end state and the names:
- 15 Dec 04:32: "With whitney and aretha, what layers are missing to get a 'desktop experience'
  similar to X11/wayland?"; 12:54: "I'm kind of hoping to get some slimmed down version of the
  current desktop. So kinda native alternative to X11. The questions then would be how cher
  orchestrates the layout etc."
- 15 Dec 04:48: the reusable Mojo library is called tina; 08:09: "the app that uses these new
  libraries (the basic window manager or whatever) to be called cher, so replace windows/windwos-phone
  with cher and cher-phone"; 08:11: "Keep the unix philosophy in mind."
- 16 Dec 12:28: "aretha whitney and cher are related enough that tina should be used to reconcile
  heavily across all of them. Then they are just the implementation. Of course tina should only
  contain library functions/structures that make sense to have in a library".
- 16 Dec 21:23 (decided, then lost and asked again on 17 Dec): the desktop's window manager program
  is cher itself; "wm" is not used any more.
- 17 Dec: cher is the terminal on workspace 1 and a browser (Ladybird on whitney) on 2, nothing of
  SDL or X (tasks/20261216-235134-cher-native-feel, -122005-ladybird-on-whitney); every device
  path is tina's, aretha, whitney and cher assume no device (tasks/20261217-005156-aretha-one-core);
  every shortcut from the leader, drilled down, no F-keys (the setup below keeps its workspaces).

## Verdict

The proposal holds, and `kernel/windows.c` at 826dd4e74 (327 lines) is already almost the whole
kernel part. The audit changes it in eight places:

1. `kind dock|home` and `raise` leave the kernel (about 80 of feature/aretha's 407 lines, a ctl
   word, a state field, a second open mode, the late-kind race and its fixes). A manager finds its
   bar or home window by its own option (`-dock TITLE`, `-home TITLE`).
2. Back is the key `BrowserBack`, which the page already sends; no BACK event.
3. No INSETS event: a window's rectangle is all its own; the on-screen keyboard is a resize.
4. A finger is a POINTER record with a contact id and pressure in the record's two reserved words;
   no second stream, no ctl line to ask for touch.
5. Paste is the paste chord plus a read of `/dev/clip`, not text records (a 256 KiB paste would be
   3,000 records through a 64 KiB pipe).
6. clipboard@0's lease nests by descent, so two sibling windows cannot both copy (EBUSY);
   `/dev/clip` has no lease.
7. The window's PID joins its state line: a manager ends a program that ignores CLOSE and groups
   a program's dialog with its window on a phone.
8. "No manager" is the smallest manager (`solo`, one window at the screen's size), not a second
   code path in every library. Until shared GPU surfaces it costs a copy, so programs that redraw
   everything keep the lease.

Costs: popups drawn in a window are clipped at its edge; a program cannot open a phone's keyboard
(browsers need the user's tap); no pointer lock under a manager in v0.

## The contract (v0), in short

- `/dev/win/new`: a window; the descriptor is its ctl. Lines: `title TEXT`, `size W H`,
  `damage X Y W H`, `fill 0|1`, `cursor WORD`. Unknown lines fail with EINVAL.
- State line: `ID W H PID FILL CURSOR TITLE`.
- `/dev/win/ID/frame`: W×H×4 bytes, RGBA rows, opaque. Later `surface HANDLE` on ctl takes its
  place (shared-gpu-surfaces).
- `/dev/win/ID/events`: input@0's 128-byte record. Types KEY 1, TEXT 2, FOCUS 4, POINTER 6 (contact
  id, pressure, a PRIMARY flag), SCROLL 7, DROPPED 11, RESIZE 12 (size and scale), CLOSE 64,
  FRAME 65, SHOWN 67. Unknown types are ignored. 66 and 68 are retired.
- `/dev/win/wm`: one manager; lines `new`, `ctl`, `damage`, `gone`.
- `/dev/clip`: read the text, write replaces it; text only, 256 KiB, any process. The page's rule
  (copy only under focus and the user's activation) is unchanged.
- No page message, import, mailbox word or browser sink is added.
- Same code across devices: a program is told its size and scale and reacts to the records that
  arrive. It never assumes a size, a pointer, a hover, a keyboard, focus or a manager's furniture.
  No device class and no capability query.

## Where things live

- Kernel (C, rebuilds no image): `/dev/win`, `/dev/clip`, `/dev/input`, `/dev/touch`.
- Mojo packages, outside the core:
  - the Dolly bindings every Mojo program needs (files, poll, `/dev/win` records, `/dev/clip`,
    processes, time), from today's `demos/windows/io.mojo` and `win.mojo`; the owner names it;
  - tina: general compute kernels (image processing, a denoiser, math, signal, media), two paths
    from one source as aretha's, on `max`, with a C ABI and a `tina` command; it takes the two-path
    base from aretha when its first kernel needs it, and aretha imports it;
  - aretha: what a frame needs (fill, blit, over, mask, triangles, damage, the compositor);
  - whitney: the program's side of the contract plus draw lists and text.
- Managers in Mojo (`wm`, `phone-shell`, `solo`) on the bindings and aretha, sharing one overview.
- Adapters: SDL2's driver, X as one window, GTK and Qt later.
- display.c stays the kernel's terminal.

## Plan

Round 11q takes 826dd4e74 unchanged: its kernel is a subset of v0, kernel and page parts rebuild
no image, and its SDL driver stays compatible with v0 (it reads only the ID and uses types 64, 65
and 67; it loses Back until SDL2 next rebuilds). Recorded as the first shape, not the final
contract.

| Phase | Lane | What | Tests |
| --- | --- | --- | --- |
| 0 | owner | Q1 to Q8 | - |
| 1 | B, feature/aretha | Kernel: remove `kind`, `raise`; add `fill`, `cursor`, PID; `/dev/clip`. Mojo managers: `-dock`/`-home` by title, the shared overview, Back as a key, contacts in POINTER, a signal to a stuck PID. Delete the C managers and `compose.c` (1,115 lines) when the Mojo ones pass. | the three browser tests, 10 of 10 alone per browser; the desks' native tests; copy in one window and paste in a sibling |
| 2 | B | The bindings package; whitney v0 on `/dev/win` only; `solo`; the Mojo terminal as its first program | one binary, by hash, under `wm`, `phone-shell` and `solo`, GPU and CPU, and with keys only; input-to-shown against display.c |
| 3 | A | Shared GPU surfaces: `surface HANDLE`; `solo` shows it with no copy | damage-to-shown against the file path (24-25 ms against the lease's 1.0 ms for a full frame in Chrome today); forged handles; quotas |
| 4 | B, one round | SDL2's driver to v0 (Back, cursor, fill, `/dev/clip`, contacts); the desktop image's X under `wm` | sdl-windows-browser 10 of 10; one SDL2 rebuild (32 images) |
| 5 | A after 3, or its own agent | tina: the package, first kernels (blur and resize, the planner's edge-aware blur, the denoiser network's layers, YUV to RGBA), `tina denoise` | each kernel equal on both paths; the denoiser task's table |
| 6 | either | docs/display.md from the contract; browser-boundary's clipboard row; the managers on Donna | the Phase 2 binary under `solo` on Donna |

On feature/aretha: revert the kernel part of a69d53f7c; `launcher.c` stays; `taskbar.c` becomes
optional and list-only, or goes.

## For the owner

1. Round 11q takes 826dd4e74 unchanged, as the first shape and not the final contract?
   Recommended: yes.
2. No taskbar by default: the manager's overview does its job, and a taskbar is an optional
   program that only lists? Recommended: yes.
3. One path for native programs: always a window, with `solo` when there is no desktop, instead
   of "a window or the display lease" in whitney and the Mojo terminal? Recommended: yes; existing
   lease programs keep the lease.
4. Back as the key `BrowserBack`, and no INSETS event? Recommended: yes.
5. Paste as the chord plus a read of `/dev/clip`; text only; readable by any program?
   Recommended: yes.
6. The window's PID in its state line? Recommended: yes.
7. Popups and menus drawn inside the window, clipped at its edge, no placement line until a real
   program needs one? Recommended: yes.
8. A name for the Mojo bindings package, separate from tina? Recommended: its own package.

## Done when

- The owner has answered Q1 to Q8 and the contract is in docs/display.md.
- Phases 1 and 2 pass their tests: the kernel holds no policy, and one binary runs under three
  managers on both paths.
- The tasks it changes (window-system, whitney, mojo-terminal, shared-gpu-surfaces) say so.

## The owner's answers (15 December 2026)

1. Round 11q takes 826dd4e74 unchanged, as the first shape: "ok".
2. "The window manager can add a taskbar, but there should be no native concept of what a taskbar is in
   aretha." No taskbar concept in aretha, whitney, tina or the kernel; a manager may draw or start one.
3. Asked whether one path (always a window, `solo`) costs performance. Answer given: yes until Phase 3
   for full-screen redraws (24-25 ms against 1.0 ms); removed by shared GPU surfaces (GPU) and direct
   scanout (CPU: `solo` with one full-screen window has the kernel present that window's frame with no
   copy through the manager). Recommended: `solo` as the one path, direct scanout in the same phase;
   lease programs keep the lease until then. The owner: "ok I confirm". One path: always a window,
   `solo` without a desktop, with direct scanout in the same phase.
4. "Why are we even talking about this? this is exactly the thing I feel should not be a part of the
   core code." Back and insets are no concepts of the window contract: the browser's Back arrives as a
   key; its meaning is the program's or the manager's.
5. Paste as the chord plus a read of /dev/clip, text only, readable by any program: "ok".
6. The PID in the state line: "Why?... no defaults like this, it should be possible to add this as a
   customization outside these tools." Dropped.
7. Popups and menus drawn inside the window, clipped at its edge: "Yes, unless they spawn a separate
   program window."
8. "Bake it in with tina. But make sure it's a LIBRARY not a program. The API should be treated as
   such, with clear contracts and thought out APIs etc." The Dolly bindings (files, poll, /dev/win
   records, /dev/clip, processes, time) are part of tina; tina has no command: a versioned library API
   with documented contracts, stable signatures and explicit errors, and a C ABI where C needs it.

## The owner on cher's layout (15 December 2026, evening)

"Yes the keyboard shortcuts are essential and can become tricky to manage. I'm leaning against tiling,
with a status bar in the bottom. I kind of think there shouldn't be any border or even close button by
default, programs can opt in to this. Would it be possible to run aretha inside aretha such that one
program can reuse the window/tiling system within itself?"

Plan (lane B, after the terminal's snappiness): tiling by default with floating on request; a bottom
status bar as a separate program showing a command's lines; no decorations by default, a program opts in
with a ctl line; shortcuts in one plain bindings file the manager reads; the layout engine as a library in
tina (in-process panes for any program); nested window spaces (a program manages a private /dev/win space
with the same wm code, children composed into its window) as a design note for the owner's approval before
kernel code.

The owner, later: "I'm leaning toward tiling. But this should belong in cher only, and other implementations can choose
different ways to orchestrate. I really like the nested window spaces you suggested, I want to go for that option."
Tiling is cher's policy only; the contract, aretha, whitney and tina stay neutral. Nested window spaces: approved
direction (design note, prototype, then a core round).

## Nested window spaces (design, lane B, 15 December night)

A window space is what /dev/win is today: a `new` file that makes windows, a `wm` file its manager
holds, and a directory per window. A program that wants windows of its own inside its window (an IDE's
panes, a multiplexer, a nested desktop) makes a space, starts its children with `DOLLY_WINDOWS` naming
it, and manages it with the same code a top-level manager uses, composing the children's surfaces into
its own window's surface.

Kernel (kernel/windows.c), the whole addition:
- `/dev/win/space`, opened: a new space, `/dev/win/sN` (N rising, never reused), whose layout is
  /dev/win's: `new`, `wm`, and `ID/frame|events|ctl` for its windows. The descriptor is the space's
  handle; read, it gives the path. The space lasts while the handle is open.
- A space is flat under /dev/win: the kernel knows no nesting, only spaces. Which space's windows a
  program composes into which window is the program's business.
- Window ids stay global (one counter), so a window is `/dev/win/ID` in the root space and
  `/dev/win/sN/ID` in space N, never both.
- `scanout` is the root space's alone (it names the display lease); in another space EINVAL.
- The handle closed (its maker exited, or closed it): each window of the space gets CLOSE, its events
  file hangs up after the records queued, and the space's paths go. Windows still open live on until
  their descriptors close, as a window whose manager left does today.
- The globals of windows.c (the window list, the manager, the scanout) become a space's fields; the
  root space is space 0. Estimated: under 100 lines.

Programs:
- One rule: a program opens `$DOLLY_WINDOWS/new`, `/dev/win/new` when the variable is unset; a manager
  opens `$DOLLY_WINDOWS/wm`. tina's `Window.open` and `Manager`, SDL's driver and launcher.c change
  their literal paths; DOLLY_WINDOWS already marks "a manager runs" for SDL and stays so.
- A nesting program: opens /dev/win/space, reads its path, starts children with
  `DOLLY_WINDOWS=/dev/win/sN`, opens `/dev/win/sN/wm` as a manager (tina's `Manager`, the same code cher's
  managers use, a layout from cher or its own), and opens its own window in its parent space.

Composition, with no copy through the CPU: each child's window is a GPU surface (whitney), which the
nesting program imports (gpu@0 IMPORT, as solo and wm do) and draws into its own surface with aretha
(a GPU-to-GPU copy per damaged rectangle); its own manager imports that in turn. One GPU copy per level;
on the CPU path, a child's damaged rows read from its frame file, as wm does now.

Input: the nesting program's window gets its records from its manager; it routes them to its children
through its space's `wm` (Manager.send), with coordinates made relative to the child, focus its own
policy. FRAME: it tells a child FRAME once its own frame with that child's damage has been presented
(its own FRAME from its manager), so a child is paced by the real screen.

Measured when prototyped: the kernel lines; a key's time to light through one nesting level against
none (expected: one more process hop, under 1 ms, and the parent's GPU copy); the frames of two levels
under output spam.

## The benchmark: the owner's setup (15 December night)

The owner's day, which cher optimizes for: tmux on workspace 1 (an agent, a terminal and Neovim in
panes), a browser on workspace 2, each full screen; a key switches workspace, a key switches tmux's
pane; a small top bar (system load and such). "I want to be able to spam F1 F2 F1 F2 and it should be
instant to switch. Same with switching panes in tmux." The keys themselves live in a dotfile and
change freely; defaults are keys no browser takes.

Targets, measured as key to light on the screen (build/exp/terminal-photon.mjs: x11grab of a strip
of the screen at 250 Hz, a key's send to the first change; bursts from the last key):
- a workspace switch: at most one frame, with no backlog when switches are spammed; switching only
  changes which window is shown (the hidden one's frame kept, presented at once);
- a tmux pane switch (keys straight through to tmux): at most one frame;
- typing, held keys and output spam in the terminal: at or under display.c's.

## Terminal snappiness (lane B, 15 December night)

Key to light, headed Chrome 156 with a GPU on Xvfb at 640x400 (at 1280x800 Xvfb reads every frame
back and caps Chrome at 20-30 Hz; a real display has no such readback, so its numbers are at or
under these). Medians: 30 single keys, 5 bursts, 3 interrupts; build/exp/terminal-photon.mjs.

| | single key | held key (33 ms) | 100 keys/s | `seq`: Ctrl+C to still |
| --- | --- | --- | --- | --- |
| display.c (the kernel's terminal, 2D canvas) | 19 ms | 35 ms | 21 ms | 31 ms |
| Chrome's floor: a bare WebGPU canvas from a worker | 10.6 ms | - | 22.6 ms | - |
| Mojo terminal, solo, GPU, before | 12.5 ms | 13.5 ms | 36-42 ms | 48 ms |
| Mojo terminal, solo, GPU, after | 10.8 ms | 9.8 ms | 16.8-17.8 ms | 34 ms |
| Mojo terminal, wm, GPU, before | 11.4 ms | 12.4 ms | 46 ms | 45 ms |
| Mojo terminal, wm, GPU, after | 11.8 ms | 10.8 ms | 11.8 ms | 38 ms |
| Mojo terminal, solo, CPU (2D canvas), before | 18.2 ms | 23.2 ms | 26 ms | 27 ms |
| Mojo terminal, solo, CPU (2D canvas), after | 18.4 ms | 26.5 ms | 26.4 ms | 27 ms |

Every case keeps 57-60 visible changes a second: no backlog grows.

What changed:
- The managers kept no input flowing while they waited for the page's frame after a present: a key
  arriving then waited in the manager up to a frame. They now keep routing input meanwhile.
- They pace their windows by backpressure (cher/pace.mojo): FRAME at once when nothing of theirs is
  on its way to the page, else when that is on the page. A lone key goes straight through, a flood
  goes at the page's rate, with no threshold. Measured against a rule by the damage's size (under a
  quarter of the screen at once): 11.5/11.5/17.5-18.5/31 under solo and 11.3/10.3/24.3/27 under wm,
  better under floods, worse for keys; not kept.
- gpu@0 retired one presented frame per page frame, so presents beyond one a frame piled up (to its
  three, then a blocked SUBMIT): a page frame now retires all of them (page side, rebuilds nothing).
- whitney no longer waits for each frame's GPU work (a round trip): it sends it; the manager's
  present follows it in WebGPU's one queue.
- Tried and measured worse: a latched FRAME a third of a frame after the page's (bursts 29-36 ms),
  waiting for the GPU after a present (two frames each in Chrome's canvas pipeline).
- Left: Ctrl+C under a flood is 3-7 ms over display.c, since a flooding terminal draws up to two
  whole screens a frame; the terminal should drain waiting output before drawing (its own side).

Final, 16 December 05:32-05:43 (load 3.5-6, not quiet; runtime f4c36a75 with spaces and the pty's
discard on INTR, feature/aretha 4adc44400; display.c measured before and after the others):

| | single key | held key (33 ms) | 100 keys/s | `seq`: Ctrl+C to still |
| --- | --- | --- | --- | --- |
| display.c, before / after | 20.4 / 20.5 ms | 28.4 / 28.5 ms | 24.4 / 26.5 ms | 24 / 29 ms |
| Mojo terminal, solo, GPU | 10.7 ms | 9.7 ms | 19.7 ms | 36 ms |
| Mojo terminal, wm, GPU | 11.0 ms | 11.0 ms | 16.0 ms | 35 ms |
| Mojo terminal in nest, under solo, GPU | 11.9 ms | 10.9 ms | 20.9 ms | 39 ms |

- With the discard, Ctrl+C under `seq` is still about 10 ms over display.c, with one more visible
  change after it (3 against 2). Under a flood the managers always have a frame on its way, so the
  shell's prompt waits for that frame to show, then for its own (up to two frames); display.c
  draws once at the page's frame. Not measured yet: what the third change is (the pty echoes no
  ^C; seq's lines written between the discard and its death, or the shell's prompt in two parts).
- Left for the core round (lane A): on the CPU path a whole frame is 4 MB written to the window's
  frame file, which waits behind the kernel's per-call cost under output floods (15-50 ms); a ctl
  `move` would spare scrolling windows most of it.

## cher's setup for the owner's day (lane B, design, 16 December 00:45)

Policy, all in cher's programs; the contract, aretha, whitney and tina stay neutral.

- Workspaces in `wm`: each window belongs to one; a workspace shows its windows tiled (a main area and a
  stack, keyboard-driven) or one full screen (monocle), the owner's own day being monocle. A switch only
  changes which windows are shown: a hidden window keeps its surface (resident on the GPU, or its
  frame file), so the other workspace is presented at once, with no redraw. Windows that ask to fill or
  float float.
- Keys: one file, `~/.config/cher/bindings`, plain lines `KEYS ACTION ARGS... # description`, read at
  start and again on SIGHUP. One leader chord, then single keys and groups (`leader w h focus left`),
  as Neovim's. After the leader (or a group's key) the manager shows a flat panel of the next keys and
  their descriptions, groups marked, drawn at once with whitney's text; any key not bound there ends
  it. Every key not bound passes to the focused window unchanged (Alt+1..4 reach tmux). Never Escape,
  F11, Super or Ctrl+Alt+Fn. Leader candidates for the owner: Ctrl+; (no browser or desktop takes it,
  no classic terminal can even encode it), Ctrl+Shift+Space (none by default; a few IMEs and editors
  bind it), Alt+Shift+Space (free by default on GNOME and Windows; some Linux window managers cycle
  with Alt+Shift). Recommended: Ctrl+;.
- A top bar: a separate program, `bar`, a window the manager finds by its title (as the phone shell
  finds its home) and keeps at the top, full width, a line high; it shows the last line a command it
  runs prints (`bar uptime`, or a script), dwm's way. No decorations by default; a window opts in
  with one ctl line, and the frame is a line of the palette's colour, square.
- The session: `~/.config/cher/session`, a shell script, starts the windows (the terminal with tmux
  on workspace 1, Ladybird under X on 2).
- Measured against the benchmark above: a workspace switch at most one frame from key to light with
  no backlog when spammed, a tmux pane switch at most one frame, the bar's update no frame of the
  terminal's.

## Phase 4, SDL2's driver to v0: written, parked (lane B, 16 December)

The driver (build/exp/phase4/SDL_dollyvideo.c on feature/aretha's machine, with its test
sdl2-window-browser.mjs and fixtures/sdl2-window.c) does Back as the key BrowserBack, the cursor as a
ctl word, fullscreen as `fill`, SDL's clipboard as /dev/clip, and a POINTER's contact as SDL's finger
(SDL_DOLLY_TOUCH 0 keeps fingers as the pointer). Parked because through cher's closure it means
rebuilding the SDL chain behind the try-it images (sdl2, sdl2-x11, xorg-server, imgui): one round.
Still to add before that round: the window space, `$DOLLY_WINDOWS/new` and its window's files there
(it opens /dev/win literally), so that an SDL program run under nest opens its window in nest's space.
With it, the comments that still name demos/windows (SDL_dollyvideo.c's driver comment, its win.h
now demos/cher/win.h, and demos/x11/xsdl/sdl.c's close) go: alone, a comment there re-stages sdl2.

## Nested window spaces (lane B, 16 December night): done

- Kernel, 99064faf2 (core round, rebuilds no image): /dev/win/space as designed above;
  demos/cher/test/spaces.c (spaces-browser.mjs).
- Userspace, 2fdf37bbf: tina's `space()`, `Space` and `Manager(path)`; whitney's `show`; cher's
  `nest COMMAND`, managing its space with wm's desk and composing it into its own window;
  nest-browser.mjs passes in Chrome and Firefox on the CPU path (the inner window on the page, a key
  to it, CLOSE when nest ends).
- On the GPU path (children's surfaces imported, no copy) nest costs about 1 ms of key to light
  over the same terminal under solo alone (11.9 against 10.7 ms; table above), 57 frames a second
  against 60 under `seq`.

Lesson (16 December, 04:45): a change to the seed's sources (977f305e5's runtime.h and libc's
terminal.c) makes `npm run image` in a working tree pin and stage a new system-build, and so rebuild
every image, the core round's work. So seed changes go on a branch of their own that only the
core round merges (core/pty-flush: NOFLSH, libc's mapping and its test), and a tree that builds
images keeps none.

## The owner's setup, the benchmark cher optimizes for (15 December 2026)

"I like to have tmux on workspace 1 and a browser on workspace 2. F1 for the terminal and F2 for the
browser. alt+1,2,3,4 for changing pane in tmux. Usually I have an agent, a terminal and neovim. Each screen
is fullscreen but I'd like to add a small top bar in cher for things like system load, and other stuff.
This kind of setup is what I want to optimize for, it should be SNAPPY. I want to be able to spam F1 F2 F1
F2 and it should be instant to switch. Same with switching panes in tmux." With keybindings in dotfiles.

Targets: F1/F2 workspace switch at most one frame key to light, no backlog under spam (the hidden window's
frame stays resident, a switch redraws nothing); Alt+1..4 reach tmux untouched, a pane switch at most one
frame key to light; a small top bar program (load and the like); workspaces and bindings in a dotfile.
Browser keys to check per browser: F1 (help), Alt+1..8 (Chrome's tabs on Linux), fullscreen with Keyboard
Lock (Chrome).

## Closed (18 December 2026, 18:59)

Done as cher: a window is pixels, events and a size (aretha@0, in the kernel's open hooks), and everything else is cher's policy or a convention (tina, the keys file).
