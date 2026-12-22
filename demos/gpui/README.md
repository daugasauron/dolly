# GPUI on whitney

A platform for [GPUI](https://www.gpui.rs), the interface library of the Zed editor, on Dolly's
[whitney](../whitney/README.md): its window, records, images, triangles and clipboard, and no X,
Wayland, WebGPU library, portal or D-Bus. Programs that use it: [Pi GPUI](../pi-gpui/README.md).

- [`gpui-whitney`](gpui-whitney/src/lib.rs) is what every version of GPUI shares, and names none of its
  types: whitney's window and events, an atlas, the canvas and the scheduler.
- [`gpui-0.2.2`](gpui-0.2.2) is that version's adapter, [`whitney.rs`](gpui-0.2.2/whitney.rs), and the
  patches that put it in: in 0.2.2 the platform's traits are private, so it lives inside the crate.
  Patches of its helper crates leave out what no program here reaches and Dolly has no port of (`reqwest`,
  `nix`).
  cosmic-text's keeps its shaping plans, as its later versions do: 0.14.2 makes one for every word,
  which was 208 ms of a 257 ms frame that laid out a transcript.

## Drawing

- Straight edges lie on whole pixels and are `whitney_fill`s. That call replaces what is under it, so
  a translucent fill is two triangles.
- Whatever is antialiased is a tile of coverage, computed once by the formulas of GPUI's shaders and
  kept in an atlas: corners, borders' curves, shadows, waves, stripes, paths. Glyphs are such tiles
  already, at their subpixel place. `whitney_triangles` draws a tile one texel a pixel, tinted by its
  vertices' colour.
- A scaled image or icon is a tile averaged to its size on the screen.
- A frame differs from the last where a hash of its draws in each block of 32 pixels does: those
  blocks, as at most four rectangles, are the damage, and only the draws that reach it go to whitney.
- A frame is asked for once something ran or GPUI drew, and the manager's FRAME releases the next: an
  idle window draws nothing.

GPUI's contrast and gamma correction of text is left out: it depends on the colour, which a tile of
coverage does not know.
