# whitney: Dolly's native renderer, the layer apps target instead of SDL or Qt

- STATUS: CLOSED
- PRIORITY: 560
- TAGS: mojo,aretha,window-system,building-block

## State (17 December 2026, 06:00)

Built, in round/seed-10 (round 16's third run): whitney's Mojo side (demos/whitney/whitney), its C
ABI (abi.mojo, whitney.h, now on `<dolly/aretha.h>`'s record), the ImGui backend and the fonts
package. Pass in Chrome and Firefox on aretha@0's kernel, 17 December: c-window-browser (8 runs,
01:47 onwards) and imgui-browser (02:19), the CPU path. Next users: Ladybird's frontend
(tasks/20261216-122005-ladybird-on-whitney: it asks one thing more, a BGRA image source) and SDL's
renderer (tasks/20261215-154307-sdl-renderer-whitney).

## The owner (15 December 2026)

"I was thinking to rewrite a new renderer similar to qt/sdl in the similar style as aretha, so apps can
target the dolly native renderer instead of those." Named whitney by the owner. It coexists with what
exists: display.c stays the kernel's terminal, SDL apps keep working through SDL's driver.

The owner, 15 Dec 08:07: "I want Iosevka nerdfont with all extra stuff to be baked in and used for all
the glyphs etc." (the whitney-fonts package: Iosevka Term Nerd Font Mono, four faces; cher's own text
joins it in tasks/20261216-125756-whitney-one-text). 17 Dec: whitney names no device
(tasks/20261217-005156-aretha-one-core).

## State (17 December 2026, 10:10)

imgui-whitney, Dear ImGui's example on whitney as a package (feature/cher-day 1a7dd52d9 and its
upstreams entry), runs on cher's workspace 2 on the GPU path, its window a surface cher imports:
dragging an ImGui window, Firefox showed 54.8 frames a second against the SDL path's 33
(tasks/20261216-235134-cher-native-feel). Next: the plan's steps for Ladybird
(tasks/20261216-122005-ladybird-on-whitney/plan.md), whitney's package and BGRA image first.

## What it is

A Mojo library with a C ABI, in aretha's style (one CPU+SIMD path and one GPU path, chosen at run time):
1. Window and events: a /dev/win window (title, size, kind) or the full page through the display lease
   or gpu@0's present when no manager runs; events (keys, text, pointer, touch, resize, close, Back);
   present with damage.
2. 2D drawing: a draw list (rectangles, scaled images, alpha, glyph runs, clips; triangles once
   aretha-triangles lands) handed to aretha.
3. Text: font loading and a glyph atlas of masks resident on the GPU (shaping later).
No widgets: a toolkit or ImGui sits on top as its own library.

First user: the Mojo terminal (tasks/20261215-132930-mojo-terminal). Window surfaces become shared GPU
surfaces when tasks/20261215-132928-shared-gpu-surfaces exists.

## Closed (18 December 2026, 18:59)

Done: whitney is Dolly's renderer (demos/whitney): ImGui, Ladybird's chrome, adele, enya and the Mojo terminal draw with it in cher.
