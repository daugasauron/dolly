# amy's ImGui app in cher: amy-gui on whitney, no SDL, no X

- STATUS: CLOSED
- PRIORITY: 800
- TAGS: cher,whitney,imgui,amy,owner

## The owner, 17 December 2026, about 21:05 (tasks/20261217-211120-cher-keys-bar)

"Ideally I want this to get merged in so amy will work in the terminal, the next step would be to
greate some imgui app for amy in cher as well."

## Where it stands

- amy in cher's terminal: cher's images lacked amy and packages@0 (only default's had them); cher
  and cher-cpu now install amy and nena (packages@0, nena@0), laneb-win 11d3a03b8.
- The X11 desktop's amy-gui (demos/desktop, Zig on cimgui over SDL2): its ImGui on whitney's backend
  (demos/whitney/imgui, imgui_impl_whitney) instead of SDL's, so it is a window of cher's like the
  ImGui demo on workspace 3, Dolly's yellow, every command a key.

## amy-gui in cher (17 December, 22:57; laneb-win e98c5fb40)

amy-gui needs no port: its SDL (sdl2-x11) has Dolly's display driver beside X11's, and under cher
(DOLLY_WINDOWS) each SDL window is a window of /dev/win. cher's session installs it (audio@0 with it,
which its SDL needs) under leader a; it lists 289 packages, 15 installed. Every command has a key now:
c categories, a all, / search, i installed only, q quit, arrows and Enter (ImGui's keyboard
navigation), shown at its foot (on a line of their own where they do not fit beside the status).
ImGuiIO is opaque to Zig (its context pointer): amy-gui-io.c sets the navigation flag and says whether
a text field takes the keys. Seen in Chrome (build/dc-probe/cher-new.mjs): leader a, a, / lua.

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

amy-gui runs in cher on whitney (leader a, "package browser" since the morning round), in main (33199c69f) and served on 9157; the owner tried cher there on 18 December ("its good").
