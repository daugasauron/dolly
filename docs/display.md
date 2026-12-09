# Display and input

One canvas, two producers: the Ghostty terminal, and the foreground program
while it holds the display lease. Keys and the pointer arrive as records in one
ring; the terminal reads them unless a program holds the input lease.

```mermaid
flowchart LR
  subgraph Wasm
    G["Ghostty plugin<br/>VT, scrollback, glyphs"]
    APP["Program with the lease"]
    FB["Two framebuffers<br/>kernel memory"]
    RING["Input ring<br/>128-byte records"]
  end
  subgraph Page
    C["canvas"]
    EV["keys, pointer, wheel, paste"]
  end
  G -- "frame" --> FB
  APP -- "dolly_display_present" --> FB
  FB -- "checked copy" --> C
  EV --> RING
  RING -- "no lease" --> G
  RING -- "input lease" --> APP
```

| Module | Gives | Code |
| --- | --- | --- |
| `display@0` | The terminal, frames, the cursor, Ctrl+Shift+C | [`host/display/`](../host/display/module.json), [`programs/ghostty/display.c`](../programs/ghostty/display.c) |
| `input@0` | Keys, IME text, paste, pointer, wheel, focus | [`host/input/`](../host/input/module.json) |
| `touch@0` | Fingers: id, position, pressure | [`host/touch/`](../host/touch/module.json) |
| `clipboard@0` | A program copies to the browser's clipboard | [`host/clipboard/`](../host/clipboard/module.json) |

## The terminal

- Ghostty's VT library, built with Zig inside Dolly, is the one resident
  plugin of the kernel, loaded from the filesystem by
  [`page/kernel-plugin.mjs`](../page/kernel-plugin.mjs) against a fixed map of
  kernel exports.
- It renders IosevkaTerm with stb_truetype into RGBA; the page only copies
  frames to the canvas ([`host/display/display.mjs`](../host/display/display.mjs)).
- Its colours are the page's CSS properties; its size the canvas's. A new grid
  is `SIGWINCH`. Ctrl+= and Ctrl+- change the font.

## A program that draws

```mermaid
flowchart LR
  A["acquire<br/>lease + generation"] --> S["set_size"] --> B["begin_frame<br/>draw RGBA"] --> P["present"] --> W["wait_frame"] --> B
  P --> R["release<br/>terminal redraws"]
```

[`host/display/display.h`](../host/display/display.h): each call takes the
lease's generation, so a call of an ended lease fails.

- Exit, a trap or a kill releases the lease. A descendant may take it over its
  holder (a game a Godot editor runs); four nest at most.
- To read keys and the pointer too, take the input lease
  ([`host/input/input.h`](../host/input/input.h)).
- `wait_frame` is not a clock: pace with `CLOCK_MONOTONIC`.

## Input

- Records are bounded and checked; what one means is decided in Wasm.
- Without a lease: keys become the terminal's bytes, the pointer selects and
  scrolls, a finger scrolls, a two-finger pinch is Ctrl+= / Ctrl+-.
- With a lease, a finger (one touch@0 does not take): a tap clicks where it
  lands, held half a second it is the right button, a drag the left's. Two
  fingers zoom and pan the page's view of the frame; the guest is not told.
- The phone's keyboard: its text arrives as it is typed (autocorrect's too),
  for a program holding the lease as a US keyboard's keys. On a phone the bar
  below the canvas has Esc, Tab, Ctrl (for the next key) and the arrows, and
  with a lease Keyboard, which opens the phone's keyboard a tap does not.
- Paste: Ctrl+Shift+V, or on a touchscreen the page's Paste button.
- Pointer lock only after a press on the canvas.
- The page's own chords (Ctrl+Shift+C, V, S, F) never reach a program.

## GPU

`gpu@0` draws over the display with WebGPU ([gpu](gpu.md)).
