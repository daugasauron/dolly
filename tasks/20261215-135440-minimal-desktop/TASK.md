# The minimal desktop: a window is pixels, events and a size; everything else is a manager's policy or a convention

- STATUS: OPEN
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
