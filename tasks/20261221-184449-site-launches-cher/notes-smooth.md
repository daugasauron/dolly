# Smoothness: scrolling, input latency, frame pacing (feature/landing-smooth)

## 21 December 2026, 22:10: handover, from reading only (WIP)

Nothing is measured: the machine was quiet for round 21g, so no build, browser or trace ran, and
this tree has no dist/ yet. Everything below is read from the source; the costs are estimates to
confirm with a trace before any of it is acted on. No code is changed on this branch.

### The path of one finger move on the landing (cher on the CPU)

1. Page, `host/input/input.mjs`: under a lease a finger is the pointer. Nothing is sent until it has
   moved 10 CSS px (`fingerMove`); then a press where it landed and drags. Drag positions are
   coalesced to one a page animation frame (`scheduleMotion`/`motionFrame`; the first after a quiet
   frame goes at once), posted to the runtime Worker, written to the ring, the reader notified.
2. cher (`demos/cher/cher.mojo`) wakes from poll, routes the record to home's events file.
3. home (`demos/landing/home.c`) wakes, starts scrolling once the pointer is 10 CSS px from the press
   (a second threshold on top of the page's), and `scroll_to` calls `draw()`: the whole screen
   rasterized again (fills, every glyph blended), once for EVERY move or scroll record of a batch,
   not once a frame. Then `ui_show`: the whole frame by pwrite to its frame file, and `damage`.
4. cher wakes on the damage, reads the window's rows, composes on the CPU, copies into the display's
   frame, presents. While a present is on its way it polls every millisecond and asks
   `display.shown()` each time (`pace.mojo`).
5. Runtime Worker, `host/display/display.mjs` `FramebufferPresenter.paint`, on its animation frame:
   the frame copied out of shared memory into an ImageData, a JavaScript loop over every pixel
   setting alpha to 255, `putImageData` of the whole canvas; then a `display-state` message to the
   page for each frame.

### Where the time most likely goes (to confirm)

- A Pixel 7's frame is 1080 x 2400 (2.6 M pixels, 10 MB); an iPhone's about 3 M. A scroll damages
  all of it, and it crosses about ten full copies a frame: home to its frame file, the file to cher,
  cher's composition, cher to the display's frame, the frame to the ImageData, the alpha pass,
  putImageData. About 100 MB of memory traffic a frame.
- Every system call of a program is a message to the runtime Worker and back
  (`page/process-supervisor.mjs` `#syscall`), and a request holds at most 1 MiB
  (`DOLLY_PROCESS_PACKET_LIMIT`): a 10 MB frame written or read is probably ten calls or more each
  way (not confirmed how libc splits them). The same Worker runs the kernel, every program's calls
  and the presenter's copy: it is the likely bottleneck, and cher's 1 ms poll adds two calls a
  millisecond to it.
- So I expect the pixel path, not the input path, to dominate on a phone, and momentum alone not to
  make it smooth. The input path costs at best two display frames (input to the Worker's paint).
- There is no momentum anywhere: home follows the pointer and stops at the release.

### Approach decided so far

In order, each to be measured before and after:

1. home (demos/landing, rebuilds only landing-home and landing):
   - the content drawn once into a buffer of its whole height; a scroll is then one write of the
     rows in view from that buffer, no rasterizing. `ui_frame` needs the view's first row and
     height apart from the buffer's (ui.c; tabs keeps them equal);
   - one draw a frame: after a show, wait for cher's FRAME record (65) before the next, adding up
     the moves and scroll records that come meanwhile;
   - momentum in home: velocity from the last 100 ms of moves by its own clock (records carry no
     time), a flick when it is above about 50 CSS px/s and the last move is recent, decaying as
     iOS's (0.998 a millisecond, stopped under about 8 CSS px/s), stepped at each FRAME, clamped at
     the ends; a press during it stops it and its release opens no tile;
   - the page already withholds 10 px: home's own 10 px threshold makes the start late twice;
   - a wheel's pixel delta is not multiplied by the screen's scale (`unit = 1`): half speed at 2x.
2. Page side of display@0 (rebuilds nothing, but every image paints through it): the copy and the
   alpha pass as one pass over 32-bit words, or a WebGL presenter that uploads straight from shared
   memory with alpha forced in the shader (removes two or three of the copies). Larger and riskier.
3. If still short on a phone: fewer pixels, a cap on the device scale the page publishes
   (`publishSurface`), as an option the landing's embedding sets. A cost in sharpness: an owner call.

Not mine, for the cher agent: `pace.mojo`'s 1 ms poll while a present flies; scanout
(`/dev/win/wm` `scanout ID`, the kernel presenting a window with no copy through the manager) does
not apply while the bar and home share the screen. A home that owned the whole screen would get it.

Where momentum cannot go: the page. Under a lease a finger is a pointer drag, and the page cannot
know the program scrolls. For the terminal without a lease the page already sends scroll records
for a finger, and momentum there would be a page-only change (`fingerUp`: keep sending
`input-scroll` each animation frame, decaying). The landing's terminal is a window of cher's and
gets pointer drags: how mojo-terminal and whitney's lists treat a drag is not read yet.

### Measuring, designed and not written

- In the page: a finger of touch PointerEvents dispatched on the canvas each animation frame (both
  browsers alike; the driver's frame callback registered before the first move, so it runs ahead of
  input.mjs's `motionFrame` as a real event does), each event's time kept; frames from a
  MutationObserver on `data-frame-sequence`; animation frames counted beside.
- Numbers: start latency (the move that crosses 10 px to the first new frame), stop latency (the
  last move to the last new frame, finger held), frames shown per animation frame while moving,
  frame gaps (median, 95th, worst), after a flick the frames and distance past the lift, and 1:1
  from home's tile positions (/tmp/landing/home).
- Chrome's `Input.synthesizeScrollGesture` (touch) for a real gesture, and a trace with V8 sampling
  for the split by thread. Headless Chrome on this machine is several times a phone: report CPU
  time a frame by thread, not only frame rate.
- Setup still to do: fill this tree from work/landing (work/setup-from.sh's dist and build part),
  once no build runs there.

### Core, if it comes to it

Not asked for yet, nothing measured. The candidates the reading points to: a frame shared without
copies between a window and its manager, and the 1 MiB request limit for frame-sized writes.
