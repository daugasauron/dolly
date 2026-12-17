# cher feels native: window dragging smooth on the Mojo stack; keys from the leader, drilled down; wm renamed

- STATUS: OPEN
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

## Measure first

Workspace 2 is the Dear ImGui demo (SDL2, `place Dear 2`). The owner's path: page pointer → input
lease → wm → the window's events file → SDL's driver → ImGui → SDL surface → frame file + damage →
wm composes (gpu@0 with an adapter) → the page. Measure frames shown per second and the delay from
a pointer move to its frame while dragging, in Firefox and Chrome, on a display with the hardware
adapter (not :1), then per stage.
