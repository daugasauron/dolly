# cher: every command a key, the bar's state, the keys panel and the config as dotfiles

- STATUS: CLOSED
- PRIORITY: 950
- TAGS: cher,ladybird,whitney,owner,0.1.11

## The owner, 17 December 2026, about 21:05 (after the demo-smooth round, tasks/20261217-185454-cher-demo-smooth)

"Ok. THIS IS WHAT I'M TALKING ABOUT. GREAT JOB CLAUDE!!!!! A few comments. The leader menu should be
INSTANT. I want to see the FPS on the top bar to the right. I want the favorites section in dolly to
be the same as on the X11 desktop. Currently the ` w shortcut shows only 1-4, I want one line saying
"1-9", that's clear enough. I want a button on the top bar to toggle between tiled layout and windowed
layout for the current workspace, this should be possible to do using leader + c (cher) + t
(toggle). Also I want some very minimalistic indicator in the top bar on how many workspaces are
"open". The idea is that every "command" has a shortcut, nothing should be possible to do from click
only. In the cher menu I also want "toggle fullscreen", f, and various commands for aligning the
currently highlighted window, maybe arrow keys. Also the font in the shortcut menu is a bit too small,
and I want it on the right instead of at the bottom, with the shortcut button in a different color.
Also, in the config, the "category shortcut" should not be duplicated, now everything was "w" in it,
it should be like "w" is a workspace category, and then the sub config is "workspace" + whatever. In
the current demo, I want both workspace 1 and to to be able to "toggle fullscreen" to make the app a
window, and then place it somewhere on the screen only using shortcuts. Also remove seconds from the
time. On the 3rd workspace, I want to switch the blue to yellow to match the dolly theme. Also, I want
ALL of the config (including things like font size on the shortcut menu, the alignment -
left/right/top/bottom, the status bar (top, etc.) to be configurable with dotfiles. Also I want to be
able to run a demo of this to compare a GPU and CPU SIMD version, so I can see the difference. After
you're done with all these tasks, continue with other stuff in tatr. Do not use subagents. Record all
work in tatr. Ideally I want this to get merged in so amy will work in the terminal, the next step
would be to greate some imgui app for amy in cher as well. I will check in tomorrow morning at 7am."

## The items

1. The keys panel at once (the 400 ms pause undone).
2. FPS in the bar, at its right.
3. Ladybird's favourites (its bookmarks bar) as on the X11 desktop's Ladybird.
4. `leader w`: one line "1-9" (workspaces 1 to 9), not four lines.
5. A bar button toggling the shown workspace between tiled and windowed (floating) layout; the
   same as leader c t. Every command a key; nothing by click alone.
6. A minimal indicator in the bar of the workspaces open (and which is shown).
7. The cher group (leader c): f toggles the focused window's fullscreen; the arrows align/place it.
8. Workspace 1's terminal and 2's Ladybird: toggled out of fullscreen into windows, placed by keys.
9. The keys panel: larger text, on the right (not the bottom), the keys in another colour.
10. The config: a group's key written once ("w" names the workspace group; its keys below it).
11. The bar's clock without seconds.
12. Workspace 3 (ImGui's demo on whitney): its blue the Dolly yellow.
13. All of it in dotfiles: the panel's text size and side (left/right/top/bottom), the bar's place.
14. A demo comparing aretha on the GPU and on the CPU (SIMD), to see the difference.
15. Then: merged (amy working in the terminal); next an ImGui app for amy in cher; other tatr work.
No subagents; all work recorded in tatr.

## Done so far (17 December, 22:07; laneb-win 0db38f3cf, cher-build compiled, the image not yet built)

- bindings.mojo: a group's name stands for its keys (`workspace+1-9 workspace`), a key `A-B` is a
  range whose key typed is the argument, the panel's lines key and text apart; settings `layout
  tiled|windowed`, `panel right|left|top|bottom`, `panel-text PIXELS`, `bar top|bottom` (and the
  bar's own `bar-clock FORMAT`). The keys file (demos/cher/keys) in that form: leader w 1-9 one line,
  leader c t layout, f fullscreen, arrows align, c center, m max, Tab cycle, q close; leader o adele.
- desk.mojo: each window full (from its asking to fill, until toggled) or laid out by its workspace's
  layout: tiled (the first the left half, the rest stacked, a thin border, the focused one yellow) or
  windowed (framed, placed by align); per-workspace layouts toggled; the bar at the top or bottom; the
  panel on its side as a column or a band, two masks (keys in the accent).
- cher.mojo: the panel at once; its state in /tmp/cher/state (workspaces, shown, layout, fps) and its
  pid in /tmp/cher/pid; a command written to /tmp/cher/command and SIGUSR1 (tina's new Told) is done
  as its key's. bar.c: the workspaces (the shown one lit, a click switches), the layout's button (a
  click toggles), cher's fps and the clock without seconds, all by cher's commands.
- ImGui's demo (workspace 3): the dark style's blues as Dolly's yellow, the ground #262626 (its test
  and the feel harness's colours with it).
- Ladybird's bookmarks: demos/ladybird/Bookmarks.json, the X11 desktop's, for both Ladybirds (staged
  in dist/static: a repository path is no trusted build input; a COPY from ladybird-browser would
  have rebuilt the Qt Ladybird).
- tina's Device: ~/.config/tina/device `cpu` puts every program of a home on the CPU; cher-cpu is
  cher's session (now the cher-session package) with that file: the two compared by their bars' fps.
- Lost and redone: my pin script reverted demos/tina (outside its kept directories) before a build;
  the tina changes were redone and committed at once, and the script keeps tina and its neighbours.

## Built and seen (22:16, Chrome with gpu@0, build/dc-probe/cher-new.mjs in laneb-win, 9157)

The leader's panel at once on the right, its keys yellow, larger; leader w: one line "1-9
workspace 1-9", n, p, c, m; leader c f: the terminal a framed window; leader c ArrowLeft: the left
half; workspace 2's Ladybird the same to the right half (its bookmarks bar the X11 desktop's:
slopshare.dev, Ladybird, htmx, Git, HTML Standard, WebAssembly, Missing Semester, Weather...);
leader c t: workspace 1 tiled (a yellow border); leader o: adele, tiled beside the terminal; the bar:
1 2 3 (the shown one yellow), the layout's button, fps, "Thu 17 Dec 22:15". The terminal had come up
windowed (only Ladybird asked to fill): it asks to fill now, as Ladybird does; adele opens in
/workspace (the home folder holds hidden files alone). cher-cpu is served at 9157/cher-cpu/.

## Tests (22:35, laneb-win 11d3a03b8 images; work/evidence-2026-12-16/cher-tests.log)

cher's workspaces (the panel on the right, the cher group: t, ArrowLeft, f), adele, Ladybird on
whitney, ImGui on whitney (its yellow) and cher's own test: each passed in Chrome and Firefox, on the
GPU and on the CPU where the test has both.

## In main (18 December, 06:22)

Merged into main --no-ff (33199c69f) on the core round (aretha@0): merge/cher-round, its images built
on the round's (seed to lint on a5b72fddc, work/night-2026-12-09/round-cher.log). Fixed on the way:
imgui-x11 compiled against the backends' headers the imgui package no longer installs (a5b72fddc);
adele's and Ladybird's tests named aretha@0, which cher-build requires since the round (2dd5b6c56).
Passed in Chrome and Firefox (work/night-2026-12-09/cher-tests.log, night-1201/build/cher-tests-*.log):
tina.test.mjs; cher's workspaces, cher, sdl-cher, nest, spaces, phone-shell and surface; adele;
Ladybird on whitney on the GPU and the CPU, its file input picked through adele ("picked hello.txt
hello from adele"); ImGui and C windows on whitney; ImGui on SDL2; deep-hedger. Served on 9157 from
night-1201 (unit cher-serve, /cher/ and /cher-cpu/; it replaced laneb-tryit-serve's pre-merge tree):
both boot to the bar and the terminal's prompt in Chrome.

## Closed (18 December 2026, 09:12)

Every item built, tested in Chrome and Firefox and merged into main (33199c69f); the owner tried it on 9157 the next morning ("its good") and gave the next round, tasks/20261218-073206-cher-morning-feedback, where item 5's tiled layout is gone at their word ("Either fullscreen or windowed is enough") and the panel moved to the left.
