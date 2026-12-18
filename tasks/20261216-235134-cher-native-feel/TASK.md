# cher feels native: window dragging smooth on the Mojo stack; keys from the leader, drilled down; wm renamed

- STATUS: CLOSED
- PRIORITY: 640
- TAGS: cher,aretha,whitney,tina,performance,ux

## The owner (17 December 08:50), after trying cher on 9157 (laneb-win, feature/cher-day)

- "on workspace 2 the windows are not snappy. The goal of the new mojo stack is that it feels
  native. This doesn't feel native. Especially dragging windows around stutters and isn't smooth.
  This is what I want to be smooth on the mojo stack. This is the main goal of today."
- Keys: "Remove F1 F2 for now. All shortcuts should be from the leader, then drill down." `` ` `` shows
  the categories (so far only `w`: workspace); `` ` w `` shows the workspace submenu: 1 2 3 4,
  next, new, and what makes sense; `` ` w 1 `` goes to workspace 1. Other apps can add shortcuts
  there. The bottom panel shows very little at each step (neovim's which-key feel).
- "The blue/yellow thing is still there in firefox and it's a bit annoying."
- "wm": "that name shouldn't be used anymore". Proposed: the desktop manager is `cher`.

## Decided (owner, 17 December 09:20)

"I want nothing SDL related on cher. workspace 1 is terminal, workspace 2 is a demo of some imgui
app using whitney. Thats it. The current setup with the top pane, keybinds etc is ok." So the cher
image: cher (the manager), bar, the Mojo terminal on workspace 1, imgui-whitney on workspace 2; no
SDL, X, fingers or gpu-window. The rename wm -> cher and the leader drill-down keys: done
(laneb-win 174e5db7f, live on 9157 at 09:05).

## State (17 December 2026, 10:10): feature/cher-day (work/laneb-win), live on 9157

- 174e5db7f: the window manager is cher (/usr/bin/cher, /etc/cher/keys, man cher; no "wm" left but
  aretha@0's own file /dev/win/wm, renamed in tasks/20261216-125756-aretha-names-sdl); every
  shortcut from the leader, drilled down: `` ` `` w, then 1-4, n next, p previous, c new, m then 1-4
  (move the window); no F-keys. The desk's next, previous and new with their checks in
  demos/cher/test/cher-desk.mojo, which passes natively (work/mojo-native, Mojo 1.2.0 and MAX 26.7;
  the test had gone stale with the full layout and was fixed with it).
- 763afc442: main's catalog fix (keptCatalog), so a build of cher keeps the rest of 9157's catalog.
- 1a7dd52d9 and its upstreams entry: the imgui-whitney package. 5a3ff607a: aretha takes a window's
  changed rows up to the GPU only when a frame draws it (a hidden workspace's window costs no upload).
- 6bcaa1f17: the cher image is cher, its bar, the Mojo terminal on workspace 1 and imgui-whitney on
  2, nothing of SDL or X (78 MB, was 100 MB). Live on 9157 since 09:28.
- The leader is `` ` `` (the owner, 16 Dec 12:17: "is it possible to make caps lock the leader? Or like
  ` ?"). Caps Lock is not tried: the browser reports it as a key, but its lock state changes other
  keys' case; measure before offering it.
- Left here: the first steps of the plan (tasks/20261216-122005-ladybird-on-whitney/plan.md), judged
  by tasks/20261217-003101-feel-harness; Firefox's blue/yellow (tasks/20261215-230803-yellow-turns-blue).

## Measure first

Workspace 2 is the Dear ImGui demo (SDL2, `place Dear 2`). The owner's path: page pointer → input
lease → wm → the window's events file → SDL's driver → ImGui → SDL surface → frame file + damage →
wm composes (gpu@0 with an adapter) → the page. Measure frames shown per second and the delay from
a pointer move to its frame while dragging, in Firefox and Chrome, on a display with the hardware
adapter (not :1), then per stage.

## Measured (17 December, private Xvfb with the RTX 5070, the core round loading the machine)

2 s of pointer moves every 8 ms dragging ImGui's "Hello, world!" window on workspace 2; frames the
page showed (probe and trace parsers: the session scratchpad's drag/):

| path | browser | frames/s | median gap | p90 | worst |
| --- | --- | --- | --- | --- | --- |
| SDL2 imgui-demo (CPU, whole frames through the kernel) | Chrome | 22.5-26.5 | 41-47 ms | 61 ms | 65-69 ms |
| SDL2 imgui-demo | Firefox | 33.4 | 31 ms | 51 ms | 88 ms |
| imgui-whitney (GPU surface, 6bcaa1f17) | Chrome | 19.5 | 62 ms | 94 ms | 131 ms |
| imgui-whitney | Firefox | 54.8 | 17.1 ms | 19.6 ms | 103 ms |

SDL's frame time went to pwrite of the whole 5.6 MB window, queued on the kernel Worker behind
cher's GPU uploads (every window's, hidden ones too). On the whitney path Chrome's own animation
frames drop to 29.5/s (page starved); Firefox is near 60. Input-to-photon latency: not yet measured.
A Fable plan of the first steps is being written (work/fable-cher-plan/).

## Closed (18 December 2026, 18:59)

Done in its parts: wm renamed cher, one leader with which-key's panel, flat and square; the drag measured (feel-harness, feel-baseline) and paced (cher-pace); what remains of smoothness is gpu-newest-frame's.
