# W: the company workspace, its design

Branch feature/workspace, tree work/workspace. Use: demos/workspace/README.md.

## The person
Knows the work, not the terminal. They see one window, a sentence, three examples and a message field.
Everything else appears because they asked for something, next to the conversation, and goes when closed.

## Decided, and why
1. The agent is an ordinary full window of cher's, not its desktop: a program opened "beside" takes the
   right half and the agent the left (cher's `align`), so neither hides the other; when it closes the agent
   fills the screen again. On a tall screen each has a tab of its own. The bar is the landing's, a tab a
   window: pointer and touch reach everything. The leader is Ctrl+` (a chat types backticks).
2. The hands are one command, `cherctl` (list, open, show, close, look, click, type, key), over cher's state
   and command files and /dev/win. It serves a shell and a script as well; Pi's tools are thin calls of it
   and of amy: find_program, install_program, open_program, windows, look_at_window, use_window. No X in
   it; no change to cher, the kernel or a host module.
3. How a program starts on cher is one list, the package cher-apps (demos/cher), taken from the landing,
   which uses it too. GridCraft, WordCraft, DeckCraft and PhotoCraft take the page on the landing; in the workspace they
   are clients of an X server in a cher window (`page x`), so the agent stays in sight. A native
   window for them is ArtCraft's winit and wgpu on /dev/win: better, four long builds, a later version's.
4. cher and its windows draw on the CPU (as the landing): a look at a window reads its frame file, which a
   GPU window has not, and the start waits for no adapter.
5. The company's part is a recipe on the package `workspace-session`: model, instructions, skills,
   repositories, packages, HTTP rows. The page enforces the rows; the module list is fixed (no nena).
6. Keeping work: the recipe itself declares snapshot@0, download@0 and upload@0 and installs transfer (cher's
   images have none of them; Codex). Restore is by the session's name. The save is tested with two tabs of
   one session, once the page's check is atomic (Codex, this round), not designed around one tab.
7. The agent's window is restarted in the same conversation when it is closed.

## Open
- A tab never saved is left without a question: the page asks only once a session was saved or restored.
- cher's commands act on the focused window. Smallest proposal, not needed yet: `align WHERE ID`,
  `fullscreen ID`, so that two windows are placed without focusing them in turn.

## For the coordinator to add
- config/*-images.txt: cher-apps, workspace-session, workspace.

## State, 22 December, 14:16
- Built: cher-apps, workspace-session, workspace (109 MB unpacked), with fix/two-tabs-save,
  fix/thread-start-waiter and fix/cher-history merged. The agent starts with `pi --continue` (Codex).
- Passed: the unit test of the tools' search (programs.test.mjs), 2 of 2. Nothing has run in a browser yet: the
  first run of programs-browser.mjs was declined at the permission prompt. No picture and no time exists.
- Written, never run: programs-browser.mjs, keeping-browser.mjs (the last answer and a file after a restore, an
  older conversation as the control, the model shut, two tabs), the persona corp-workspace with its gateway
  (pins are zeros), dolly-build's offer of packages the recipe does not install, the landing on cher-apps
  (not rebuilt, its tests not run).
- Pi GPUI's package builds and opens in cher (G); not in the workspace yet.
- To do: pi-dolly's start notice only in Pi's terminal mode (dolly-tools.js), as it speaks of the terminal.
- A tab never saved: the company's page asks before leaving (main.mjs); the site's workspace page does not.
