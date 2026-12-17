# amy's ImGui app in cher: amy-gui on whitney, no SDL, no X

- STATUS: OPEN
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
