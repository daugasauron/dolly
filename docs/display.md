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
  plugin of the kernel, loaded by
  [`page/kernel-plugin.mjs`](../page/kernel-plugin.mjs) against a fixed map of
  kernel exports.
- It is display@0's, as its page side is, and no image's: the `display` package
  of the page's image directory (the plugin, its fonts, `/etc/termcap`), laid
  over every session display@0 runs in once the image is restored
  ([`host/display/terminal.mjs`](../host/display/terminal.mjs)). A change to it
  rebuilds no image; an image directory with an image people open holds it.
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

## Windows

A window is its pixels, its events and its size: files of `/dev/win`, the
`aretha@0` module's ([`host/aretha/aretha.h`](../host/aretha/aretha.h), the
protocol; [`host/aretha/kernel.c`](../host/aretha/kernel.c)), shown by a window
manager, an ordinary program that holds the leases. Everything else is a
manager's policy.

- `/dev/win/new`: opened read-write, a new window; the descriptor is its ctl,
  and the window lasts while one is open. Lines written: `title TEXT`,
  `size W H` (1 to 65535; its pixels black, all of it damaged),
  `damage X Y W H`, `fill 0|1` (asks for the screen's size) and
  `cursor WORD` (display@0's name, as `default`, `text`, `pointer`,
  `hidden`; `captured` asks the manager to hold the pointer, as a game aims) and `surface HANDLE` (the pixels are that gpu@0 buffer, which the
  manager imports; 0 is the frame file). Lines of one write change the state together: a window
  with a surface takes a new size as `size W H` and `surface HANDLE` in one. An unknown line is EINVAL. Read: the
  state line `ID W H FILL CURSOR SURFACE TITLE`.
- `/dev/win/ID/frame`: W x H RGBA pixels, rows top to bottom. The program
  writes it, then `damage`.
- `/dev/win/ID/events`: input@0's 128-byte records, KEY, TEXT, FOCUS,
  POINTER, SCROLL, MOTION and CAPTURE (while the pointer is held for the
  window), DROPPED and RESIZE (the size to take), and the manager's
  CLOSE (64), FRAME (65: the last damage is shown, draw the next) and SHOWN
  (67). A POINTER's contact (0 the mouse) and pressure are its two reserved
  words, a RESIZE's first the screen's scale in thousandths (0 unknown), as
  input@0's SURFACE has the device's; Back is the key `BrowserBack`, except in a frame, where Back is the
  embedding page's.
- `/dev/win/wm`: the manager's, one at a time. Read: `new` and `ctl` with the
  state line's fields, `damage ID X Y W H`, `gone ID`. Written:
  `scanout ID`: while the manager's display lease is shown at that window's
  size, the kernel presents each of its damages itself, with no copy through
  the manager.
- `/dev/win/space`: opened, a new window space `/dev/win/sN` with the same
  files (no `scanout`): a manager runs its children there
  (`DOLLY_WINDOWS=/dev/win/sN`) and composes them into its own window. Closed,
  each of its windows is told CLOSE, and the space goes with its last window.
- `/dev/clip`: Dolly's clipboard, text, 256 KiB. Any program reads it or
  writes it; a user's paste puts the browser's text there, then its chord's
  keys reach the focused window.

The managers are `demos/cher`'s: a desktop's (`cher`), a
phone's (`phone-shell`) and a screen's with one window (`solo`).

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
