# The terminal in Mojo

A second terminal beside the kernel's (`programs/ghostty/display.c`, which stays): libghostty-vt
for the screen, drawn by [whitney](../whitney) with [aretha](../aretha) on its CPU+SIMD or GPU
path. Its plan is `tasks/20261215-132930-mojo-terminal`.

So far, its painting ([`paint.mojo`](paint.mojo)): the screen's dirty rows of cells, as
libghostty-vt's render state reports them, become whitney draws with their damage:
- each row's background;
- runs of cells sharing another background, one fill each;
- text from the glyph atlas;
- underlines and strikethroughs;
- the cursor.

Waiting:
- the binding to libghostty-vt's render state, which is tested in Dolly;
- its window, once the desktop's design is decided (`tasks/20261215-135440-minimal-desktop`).

Test: [`test/terminal-paint.mojo`](test/terminal-paint.mojo) paints a screen on both paths, checks
pixels and that both paths' frames are equal, and times a 200 by 60 screen repainted whole and one
dirty row.
