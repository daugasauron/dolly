# WordCraft has no minimize, maximize and close buttons at its top right; GridCraft has them

- STATUS: OPEN
- PRIORITY: 150
- TAGS: ui,craft

The owner, 5 December 2026: "In WordCraft I don't see plus minus x in top right, but I do in
gridcraft, why? can it be fixed?"

Why, read from the sources on 5 December: GridCraft draws its own title bar with the window
controls on Linux and BSD (`apps/gridcraft/src/main.rs`: `window_controls` unless
`GRIDCRAFT_SYSTEM_TITLEBAR`, then `with_decorations(false)`). WordCraft has no such code: it asks
for the system's frame and leaves the controls to the window manager. Dolly's winit platform
(`demos/craft/platform/winit/window.rs`) ignores `set_decorations` and answers `is_decorated()` with
false, so no one draws WordCraft's frame. DeckCraft and PhotoCraft are to be checked the same way.

The fix belongs to whatever draws frames, not to a patch of WordCraft: on the desktop, the window
manager's frame for a window that asks for decorations; on the page, where the window fills the
canvas, the same controls drawn once by the platform for every craft app that asks for them.

Done when WordCraft shows working minimize, maximize and close controls on the desktop and on its
own page, as GridCraft does, with a case in its browser test.
