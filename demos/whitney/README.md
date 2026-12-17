# whitney

Dolly's native renderer: the layer apps target instead of SDL or Qt, drawing with
[aretha](../aretha) on its CPU+SIMD or GPU path, with a C ABI. Its design is
`tasks/20261215-133140-whitney`.

So far:
- its window ([`whitney/window.mojo`](whitney/window.mojo)): a `/dev/win` window (tina's) drawn with
  aretha on either path, its damaged rows written to its frame file, under whatever manager runs
  (`cher`, `phone-shell`, or `solo` where there is no desktop); rows that only move (a scroll) move
  within it rather than being drawn again;
- its drawing ([`whitney/draw.mojo`](whitney/draw.mojo)): a frame's aretha draws (rectangles,
  scaled images, alpha, text) with a stack of clips;
- its text ([`whitney/text.mojo`](whitney/text.mojo)):
  - loads a font, through stb_truetype in [`glyphs.c`](glyphs.c);
  - packs each glyph into one aretha mask, the atlas, the first time it is shown;
  - turns a line of text into mask draws from the atlas;
  - its font, which every whitney program draws with: Iosevka Term Nerd Font Mono in four faces
    (the bold, italic and bold italic ones read the first time a glyph needs them), then for what
    it lacks Noto Sans JP, Droid Sans Fallback and Noto Emoji where an image has them.

Its C ABI ([`whitney.h`](whitney.h), [`abi.mojo`](abi.mojo)): a window, its records, images, and a
frame of fills, images, triangles and text presented over its damage, for programs in C. The
package `whitney` ([`Dollyfile-whitney`](Dollyfile-whitney)) builds it as `libwhitney.a`
(`mojo build --emit object abi.mojo` with `glyphs.o`) and installs `whitney.h`; a program's recipe
USEs it and max and links `-lwhitney -lmojo-rt -lmojo-gpu -lm`.

Dear ImGui on whitney ([`imgui/`](imgui)): its platform and renderer backend
([`imgui_impl_whitney.cpp`](imgui/imgui_impl_whitney.cpp)), ImGui's draw data as aretha's triangles and
its textures as whitney's images, and upstream's example's windows on it ([`imgui/main.cpp`](imgui/main.cpp)).

## Images

- `whitney-fonts`: Iosevka Term Nerd Font Mono, four faces, as Nerd Fonts releases it.
- `whitney`: the package of `libwhitney.a` and `whitney.h`.
- `imgui-whitney`: Dear ImGui's example windows drawn by whitney.

Tests:
- [`test/text.mojo`](test/text.mojo) draws lines through the atlas on the CPU and the program's
  device, compares every pixel, checks a clipped line, and times a terminal's screen of text.
  Natively: `cc -c -I DIR_OF_stb_truetype.h glyphs.c` and
  `mojo build -I ../aretha -I ../tina -I . -Xlinker glyphs.o -Xlinker -lm test/text.mojo`.
- [`test/c-window-browser.mjs`](test/c-window-browser.mjs) builds the C ABI and a C program on it
  ([`test/c-window.c`](test/c-window.c)) in a session: its fill, triangles, texture and text on the page.
- [`test/imgui-browser.mjs`](test/imgui-browser.mjs) builds ImGui's example on whitney: its windows
  drawn, a click closing one.
