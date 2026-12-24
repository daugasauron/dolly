# Libraries for games

raylib, Box3D and Lua 5.5 built inside Dolly from upstream's sources, as packages.

## Images

- `raylib`: raylib 6.2 with its software renderer and a Dolly platform backend.
- `box3d`: libbox3d, the Box3D physics library.
- `lua5.5`: Lua 5.5: `lua5.5`, `luac5.5` and its library, beside Lua 5.1.

`raylib`'s Dolly platform: `InitWindow` shows the frames through `display@0`, keys, text and the
pointer come from `input@0`, and `GetTime` runs. A hidden window, or a program holding the display
itself (`<dolly/raylib.h>`), renders to memory.

Test: `npm run test:demos -- gamedev`.
