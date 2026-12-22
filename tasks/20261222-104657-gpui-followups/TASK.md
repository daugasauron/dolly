# GPUI, Pi GPUI and Padu: what is left after 0.1.11

- STATUS: OPEN
- PRIORITY: 100
- TAGS: gpui,padu,landing,performance,0.1.12

- A shadow costs a frame. Padu's slowest frame is its first, 71 ms, most of it its welcome dialog's shadow: 29 ms drawn
  on the CPU in `gpui_whitney::shapes::shadow`, 20 ms uploaded in `Atlas::take_up`, nearly all in `setMemory`. One run in
  Chrome on the CPU path, traced by Padu's agent on 22 December, not repeated.
- Pi GPUI opens larger than a 1280x800 page: its window's right and bottom edges are outside the screen (seen on the
  landing, 22 December). Padu's fits in width. A first size within the screen is cher's or the program's to choose.
- Pi GPUI and Padu have no icon on the landing, which shows their letter.
- `Pi GPUI`'s frames wait behind cher's in Chrome: 20261222-095837-gpu-batches-wait-for-another-scope.
