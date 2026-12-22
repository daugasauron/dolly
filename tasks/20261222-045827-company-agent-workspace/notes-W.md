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
   one session.
7. The agent's window is restarted in the same conversation when it is closed.

## For the round
Counted by a script over the recipes' FROM and INSTALL rows, from the merge base 9e300ed01.
- New: cher-apps, workspace-session, workspace, pi-gpui, pi-gpui-crates.
- Changed: cher-build and mojo-terminal (fix/cher-history), pi-dolly, landing-home, landing, xorg-server (Xsdl's
  title is its program's).
- Over them, 19: cher, cher-cpu, cher-phone, cher-session, classicube-agent, data-pi, desktop, dollyfile-studio,
  home-planner, pi-agent, pi-desktop, pi-llm, pi-local, pi-minimal, pi-runtime, rts-arena, seven-kingdoms, slopyard,
  terminal. Of these desktop and cher-phone stand over xorg-server.
- The personas office and classroom install xorg-server from npm at 0.1.10's pins: they change when repinned.
- Lists, not edited by me:
  - config/domain-pages-images.txt: `workspace` (its closure brings the other four; test/dollyfile-graph.test.mjs
    fails until then).
  - config/npm-images.txt: amy, amy-categories, cher-apps, cher-build, evince, gpicview, ladybird-whitney,
    mojo-terminal, mousepad, pi-gpui, urw-base35-fonts, whitney-fonts, workspace-session. The persona cannot be
    installed from npm without them.
  - amy's categories: `workspace` and `pi-gpui`, if people should find them in the menu.
  - docs/licences.md and licences/index.html are written by `node scripts/upstreams.mjs`: run it after the merge.

## Open
- cher's commands act on the focused window. Smallest proposal, not needed yet: `align WHERE ID`,
  `fullscreen ID`, so that two windows are placed without focusing them in turn.
- GridCraft, WordCraft, DeckCraft and PhotoCraft need WebGPU. Without it the agent opens a copy to read.
- "No GPU" lies over Send for about 9 s, its link where Send's lower half is (1200x780).

## State, 22 December, 18:25
- Built and passing in Chrome and Firefox: programs, tour (9 programs), keeping, first-click (no WebGPU, 1200x780),
  phone (by finger), the persona corp-workspace from npm packages with its hostile repository, the landing on
  cher-apps with all its tests, landing-gpu on :155.
- Ten of ten in each browser, headless, on the present images: phone, programs, first-click, landing and tour at load
  4 to 12; keeping at load 8 to 17; the persona. The phone's test had failed twice in Chrome: it read adele's
  size once, before adele had answered cher. It waits now, and so do the other tests that looked once.
- On the phone adele has the screen 13 to 92 ms after its window comes (20 runs, load 5 to 8).
- The shipped page, 5 loads each at load 25 to 28: the field after 3 s (Firefox up to 5.5), Pi ready after 5 to 12 s.
- Not shown: a real model's behaviour (all models are scripted), a real phone, signing in with a real account.
