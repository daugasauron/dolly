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

## 21 December 2026, 22:40: stream C, written while the machine is quiet (not built)

Merged feature/landing (176e7f27a) into this branch first.

### scroll.c (mine): what it does

- 1:1: from the move past the slack on, the page's top is the press's top plus the pointer's
  distance from the press: the content stays under the finger, no lag of the slack.
- Velocity at the lift: the least squares line through the moves of the last 100 ms (at least 20
  ms of them where there are), by home's clock at reading (records carry no time); none when the
  last move is 80 ms old (a finger held still, then lifted).
- Glide: iOS's normal deceleration, 0.998 a millisecond, as a function of time (not per step), so
  a late frame shows where the page is by then; starts above 50 CSS px/s, stops under 8 CSS px/s,
  at most 8 CSS px/ms. `scroll_step` asks for its next turn in 16 ms; home shows one per FRAME.
- Ends: a pull past an end moves the page a third of the finger; let go there, or a glide that
  crosses an end (at the moment it crossed, computed), springs back, critically damped at 0.02/ms
  (settled in about 400 ms).
- A press during a glide or spring stops it and its release is no tap. A pointer move with nothing
  held stops a glide too: that is how a finger set down reaches home (input.mjs below); the press
  the page sends at that finger's lift (a tap) is no tap when it comes at the same y within 1 s.
- Checked natively (gcc, a simulation in scratch): flick of 30 px a frame, 1.88 px/ms, glides 929
  px in 2.6 s; held then lifted: no glide; flick into the top: 43 px past, settled in 400 ms;
  pulled 300 past: shows 100, back in 340 ms; a finger during a glide stops it, its tap is none.

### input.mjs (mine)

Under a lease the page sent nothing at a finger's touch-down: a tap's press came at the lift, so a
glide could only stop when the finger lifted. Now the pointer comes where the finger lands at
once, as a move with no button (`fingerDown`); buttons as before. Checked against the tests that
read pointer records under a lease: phone.c ignores moves; touch@0 takes fingers before input@0.

### Needed in stream A's files (home.c, ui.c): for the coordinator

Applied in this tree, uncommitted, to build and measure; the diff is
`git diff -- demos/landing/home.c demos/landing/ui.c` in work/landing-smooth (copied below at the
checkpoint). What it does:
1. A pull past an end is shown: `scroll_to` allows half a window past either end; `ui_show`
   writes the window whole from a scratch buffer with the background past the page
   (`show_pulled`); the keys and the wheel stay within the page (`page_top`).
2. No 4 ms sleep before each scroll frame: once FRAME has come, poll's timeout is 0, not 4.
3. No icon decoded while a scroll is held, gliding or waiting for its frame.
4. `scroll.slack = px(6)` (the page already withholds 10 CSS px of a finger; 6 leaves a mouse
   click's jitter a tap and crosses on the first move a finger sends) and `scroll.unit`, the scale.

### Read, to measure first

libc writes in 16 KiB packets (`IO_CHUNK`, libc/musl/src/dolly/files.c): home's `ui_show` of a
scroll writes the whole window with one pwrite, which is 580 system calls for a Pixel 7's 1082 x
2084 window (9 MB), each a round trip to the runtime Worker. Reads go in 1 MiB packets (cher reads
the window in 9 calls), and display@0's present in 1 MiB packets (10 calls a frame). If the trace
shows the 580 calls as the cost, the program-side remedy is a write of 1 MiB packets by the
process call itself (as libdolly-display's present does), and the core's is libc's packet size.

## 22 December 2026, 00:30: built and measured (work/landing-smooth)

### How this tree builds

dist: work/landing's without snapshots, packs and static sources (copied, 0.5 GB), the static
sources of the landing's closure (copied, 0.3 GB), `landing` and `landing-home` copied; the
other snapshots and packs of the landing's closure hard-linked from work/landing (the build writes a
snapshot to a temporary file and renames it, never in place; copies would have taken the disk
under 25 GB). `.cache`: links to the root's, its `*-source` directories `cp -al`. `cher.mojo` set
back locally (not committed) to caa619485~1, the version its built cher-build has, so that a
landing build does not rebuild cher-build. A landing build then takes 30 to 40 s.

### Found on the way (stream A's files; all in the change below or already fixed by A)

- `read_list` dropped every tile (`tile_of(made->package) != made`: the new tile is not counted
  yet, so it is never found): home showed only the page's links.
- The glide's first step came 250 ms after the lift: right after a release nothing is pending,
  `wait` is still the -1 of the held press, so poll slept its 250 ms. Now the release sets
  `wait = 0`. Measured: frames stopped 260 ms after the lift of every flick toward the top.
- `tileAt`/`openTile` in landing.mjs (A's, not changed): /tmp/landing/home gives places in home's
  window, which lies under the bar (116 frame pixels on a Pixel 7, 44 CSS px on a desktop); a tap
  at `box.y + (y + height / 2) * box.scale` lands that far above the tile's middle, outside a
  tile 60 CSS px tall. scroll-browser.mjs reads home's window height from `/dev/win/*/ctl`.
- The letter key goes to the next tile after the selected one: `t` went to Truck Town (A has
  since changed `arrive` to Enter alone).

### Numbers (headless, this machine; 1-minute load of 16 cores beside each)

scroll-browser.mjs on feature/landing 2db844dde merged with this branch and the change below,
Chrome's Pixel 7 (frame 1082 x 2202) and Firefox (412 x 839), min / median / max of 10 runs each,
10 of 10 passed in each browser (load 4.8 to 5.9 in Chrome's, 4.1 to 4.6 in Firefox's):

| | Chrome | Firefox |
| --- | --- | --- |
| slow drag: first frame after the move past 10 CSS px (ms) | 9 / 12 / 19 | 8 / 11 / 15 |
| slow drag: frames shown per display frame | 0.86 / 1 / 1 | 0.96 / 1 / 1 |
| slow drag: longest wait for a frame (ms) | 21 / 24 / 35 | 30 / 31 / 32 |
| flick (252 CSS px in 100 ms): glide after the lift (CSS px) | 1068 / 1083 / 1091 | 1048 / 1059 / 1067 |
| flick: frames for (ms) after the lift | 1502 / 1512 / 1516 | 1467 / 1499 / 1516 |
| finger resting during a glide: frames while it rests | 0 / 0 / 0 | 0 / 0 / 0 |
| flick past the top: springs back to it | 10 of 10 | 10 of 10 |
| real gesture (CDP, 300 CSS px): moved (CSS px); first frame (ms) | 315 (once 591: it lifted moving); 7 / 10 / 18 | |

Before (feature/landing's home and scroll.c, same test, 3 runs each, load 6.7 to 7.7): slow drag
first frame 4 to 19 ms, 0.78 to 0.96 frames per display frame in Chrome (1 in Firefox), longest
wait 31 to 35 ms; a flick stops dead at the lift (glide 0). After, at the same load (5.9 to 7.0):
0.96 to 1.04, longest wait 23 to 32 ms, glides as above.

A continuous drag up and down for 2 s (probe, Chrome, with a V8 trace, load about 4): before 0.97
frames per display frame, waits median 16.6 / 95th 22.7 / worst 31.1 ms; Firefox 0.98, 16.1 /
25.5 / 32.1. On this machine the frame path keeps the display's rate already: what was missing is
the feel (no glide, a stop only at the lift, no ends), and the start of a glide.

### Where a frame's time goes (Chrome trace, CPU time per frame while dragging)

- runtime Worker (kernel, every system call, the presenter): 5 to 6.5 ms. Of it: the presenter's
  copy out of shared memory with its alpha pass 1.7 to 2.1, putImageData 0.4 to 0.7, cher
  reading home's window (`read_at`) 0.5 to 0.6, cher's present into the display's frame
  (`display_call`) 0.5, home's write of its window (`write_at`) 0.25 to 0.5, the 580 calls of that
  write (signal, ring, dispatch) about 1.
- cher: 3.7 to 4.7 ms. home: 1.0 to 1.7 ms (0.8 of it libc's memcpy into 16 KiB packets). The
  page's main thread: 0.5 ms.
- A phone is several times slower a core: the runtime Worker is the one to gain on.

### Tried and not kept

- The presenter's copy and alpha pass as one pass over 32-bit words (display.mjs): paint 197 to
  222 ms per 2 s against 218 to 240 before, three runs each: within the noise. A V8 benchmark of
  the two on a Pixel 7 frame: 0.92 ms each. Not changed.
- home's window written in 1 MiB packets through `dolly_process_call` (in ui.c, as
  libdolly-display's present does) instead of libc's 16 KiB: the runtime Worker 5.97 against 6.52
  ms a frame, home 1.03 against 1.68 ms. Real but small here; the place for it is libc (below),
  for every program's large writes, not the landing. Not proposed for tonight.

### For the core batch (measured case, not done)

libc's write and pwrite send 16 KiB a call (`IO_CHUNK`, libc/musl/src/dolly/files.c), reads 1 MiB:
a window's frame of a Pixel 7 is 580 calls, each a round trip to the runtime Worker, for every
program that writes a frame file (tina's C and Mojo sides both go through pwrite). Packets of up
to the 1 MiB limit save about 0.5 ms of the runtime Worker and 0.65 ms of the program a frame here.
Beyond that the frame path's floor is its copies (home to the kernel, the kernel to cher, cher to
the display's frame, the frame to the canvas): a window's frame shared with its manager without a
copy is the core's next step for phones.

### The change for stream A (home.c, ui.c), on feature/landing 2db844dde

Verified with scroll-browser.mjs 10 times in each browser on 2db844dde merged with this branch.
`git apply` it in work/landing (the block below, from `diff --git` on):

```diff
diff --git a/demos/landing/home.c b/demos/landing/home.c
index 0f92cd8..7ec6a83 100644
--- a/demos/landing/home.c
+++ b/demos/landing/home.c
@@ -102,7 +102,7 @@ static void read_list(const char *path) {
     tile *made = &tiles[tile_count];
     char *at = field(line, made->package, sizeof(made->package));
     field(at, made->name, sizeof(made->name));
-    if (tile_of(made->package) != made) continue; /* Listed twice: once is enough. */
+    if (tile_of(made->package) != NULL) continue; /* Listed twice: once is enough. */
     made->group = group_count - 1, made->state = ABSENT;
     ++tile_count;
   }
@@ -352,10 +352,17 @@ static void show_tile(int index) {
   write_state();
 }
 
-static void scroll_to(int wanted) {
+/* A top within the page. */
+static int page_top(int top) {
   const int most = (int)frame.rows - (int)frame.height;
-  if (wanted > most) wanted = most;
-  if (wanted < 0) wanted = 0;
+  return top > most ? most : top < 0 ? 0 : top;
+}
+
+/* The page's top shown: past an end by at most half the window, as a finger pulls it (scroll.c). */
+static void scroll_to(int wanted) {
+  const int most = (int)frame.rows - (int)frame.height, pull = (int)frame.height / 2;
+  if (wanted > most + pull) wanted = most + pull;
+  if (wanted < -pull) wanted = -pull;
   if (wanted == frame.scroll) return;
   ui_scroll(&frame, wanted);
   ui_show(&frame);
@@ -596,8 +603,8 @@ static void select_tile(int index) {
   selected = index;
   draw_tile(before);
   show_tile(index);
-  if (tiles[index].y < frame.scroll) scroll_to(tiles[index].y - px(14));
-  else if (tiles[index].y + tiles[index].height > frame.scroll + (int)frame.height) scroll_to(tiles[index].y + tiles[index].height + px(14) - (int)frame.height);
+  if (tiles[index].y < frame.scroll) scroll_to(page_top(tiles[index].y - px(14)));
+  else if (tiles[index].y + tiles[index].height > frame.scroll + (int)frame.height) scroll_to(page_top(tiles[index].y + tiles[index].height + px(14) - (int)frame.height));
 }
 
 /* The tile beside the selected one: the nearest whose middle lies that way. */
@@ -649,9 +656,10 @@ int main(void) {
     struct pollfd ready[3] = {{.fd = frame.window.events, .events = POLLIN}, {.fd = fetch_fd, .events = POLLIN}, {.fd = links_fd, .events = POLLIN}};
     /* The first frame waits a moment for the screen's size and scale, which cher sends a full
      * window; once it is shown the icons are read, one a turn, while nothing else asks. */
-    const int polled = poll(ready, 3, !sized ? 100 : scroll_want >= 0 ? 4 : icons_read < tile_count ? 0 : wait >= 0 && wait < 250 ? wait : 250);
+    const int scrolling = scroll_want >= 0 || scroll.down || wait >= 0;
+    const int polled = poll(ready, 3, !sized ? 100 : scroll_want >= 0 ? (frame_owed ? 4 : 0) : icons_read < tile_count && !scrolling ? 0 : wait >= 0 && wait < 250 ? wait : 250);
     if (!sized && polled <= 0) sized = 1, ui_resize(&frame, frame.width, frame.height), draw();
-    if (sized && polled <= 0) read_icon();
+    if (sized && polled <= 0 && !scrolling) read_icon();
     if (ready[1].revents) {
       const ssize_t got = read(fetch_fd, fetch_text + fetch_length, sizeof(fetch_text) - 1 - fetch_length);
       if (got > 0) fetch_length += (size_t)got, fetch_text[fetch_length] = 0, fetch_progress();
@@ -702,10 +710,10 @@ int main(void) {
       } else if (record->type == DOLLY_ARETHA_SCROLL) {
         /* Lines and pages as so many pixels; a pixel's are thousandths. */
         const int unit = record->action == 0 ? 1 : record->action == 1 ? px(40) : (int)frame.height;
-        scroll_want = (scroll_want >= 0 ? scroll_want : frame.scroll) + (int)((long long)record->y * unit / 1000);
+        scroll_want = page_top((scroll_want >= 0 ? scroll_want : frame.scroll) + (int)((long long)record->y * unit / 1000));
       } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_PRESS) {
         pressed = tile_at(record->x, record->y);
-        scroll.slack = px(10);
+        scroll.slack = px(6), scroll.unit = (int)frame.scale;
         scroll_press(&scroll, record->y, frame.scroll, now_ms());
       } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_MOVE) {
         /* A press that moves far is a scroll, not a tap: a finger's drag, or the mouse's. */
@@ -721,7 +729,8 @@ int main(void) {
       } else if (record->type == DOLLY_ARETHA_POINTER && record->action == DOLLY_ARETHA_RELEASE) {
         const int over = tile_at(record->x, record->y);
         if (scroll_release(&scroll, now_ms()) && pressed >= 0 && pressed == over) select_tile(over), activate(over);
-        pressed = -1;
+        /* The page may move by itself from now (a flick's glide): its first step at once. */
+        pressed = -1, wait = 0;
       }
     }
   }
diff --git a/demos/landing/ui.c b/demos/landing/ui.c
index 0b311c4..a49def1 100644
--- a/demos/landing/ui.c
+++ b/demos/landing/ui.c
@@ -172,9 +172,31 @@ int ui_text(ui_frame *frame, int x, int y, int size, const char *text, uint32_t
   return x;
 }
 
+/* The window's rows from a top past the page's end (a finger's pull): the background beyond it,
+ * the whole window written and damaged at once. */
+static void show_pulled(ui_frame *frame) {
+  static uint32_t *rows;
+  static size_t room;
+  const size_t width = frame->width, size = width * frame->height;
+  if (room < size && (rows = realloc(rows, size * 4)) == NULL) perror("landing"), exit(1);
+  if (room < size) room = size;
+  for (int row = 0; row < (int)frame->height; ++row) {
+    const int page = frame->scroll + row;
+    uint32_t *to = rows + (size_t)row * width;
+    if (page < 0 || page >= (int)frame->rows) for (size_t x = 0; x < width; ++x) to[x] = UI_BACKGROUND;
+    else memcpy(to, frame->pixels + (size_t)page * width, width * 4);
+  }
+  if (tina_window_rows(&frame->window, 0, frame->height, rows) != 0) perror("landing: frame");
+  tina_window_damage(&frame->window, 0, 0, frame->width, frame->height);
+}
+
 void ui_show(ui_frame *frame) {
   int top = frame->dirty_top, bottom = frame->dirty_bottom;
   frame->dirty_top = frame->dirty_bottom = 0;
+  if (frame->scroll < 0 || frame->scroll + (int)frame->height > (int)frame->rows) {
+    show_pulled(frame);
+    return;
+  }
   if (top < frame->scroll) top = frame->scroll;
   if (bottom > frame->scroll + (int)frame->height) bottom = frame->scroll + (int)frame->height;
   if (top >= bottom) return;
```

## 22 December 2026, 01:30: input@0's tests on the input.mjs change; a trap above 2304 rows

- phone-browser (a finger as a leased program's pointer: the path changed) 10 of 10 in Chrome (load
  4.3 to 5.4) and 10 of 10 in Firefox (load 4.4 to 8.7). touch-browser and input-keys-browser once
  each in both, pass; pointer-browser on :150 under its lock, both pass. shell-browser cannot run
  here: its /custom/rebuild/ route needs packs only work/night-1201 holds (the morning round runs
  it); it has no finger. sdl2 and desktop: the morning round.
- Chrome's CPU throttling (CDP, 4x) changes nothing in the probe (0.97 frames per display frame
  either way): it does not reach the Workers, so it is no phone stand-in. WebKit (WPE, 412 x 839)
  holds 0.89 frames per display frame on the continuous drag, waits 16 / 31.5 / 33 ms.
- cher traps ("unreachable" in its Wasm) and the image's entry exits whenever the canvas is taller
  than DOLLY_DISPLAY_MAX_HEIGHT (2304) device pixels: Chrome at 393 x 852 by 3 (frame 1179 x 2304)
  and 1000 x 2600 by 1 (frame 1000 x 2304) trap; 393 x 760 by 3, 1179 x 2304 by 1 and the Pixel 7
  do not. An iPad in portrait (2732) and a large iPhone without Safari's toolbars are that tall.
  Not fixed (cher's, or input@0's surface record, which is not capped as the display's frame is).

## 22 December 2026, 02:00: the spring past the top was never shown; the test's finger by the clock

Stream A's run of scroll-browser.mjs in Firefox at load 20 read 193 for 204 after the flick to the
top. The cause was home's, not the test's: home took a wanted top of -1 as "none", so every top
above the page's (a pull past the top, and the spring back from it) went unshown. The page stopped
where it last was below the top (11 pixels there) for the spring's 400 ms and then jumped to the
top; the test's two reads 300 ms apart fell in that stop. "None" is now INT_MIN (`NO_SCROLL`), and a
pull past the top shows the band (1.0 frames a display frame while pulling, where it showed none).

The test changed with it:
- the finger moves by the clock (a frame that comes late finds it further on, as a finger is), and
  a flick lifts as it arrives, in the frame of its last move, as a finger lifts while moving;
- the spring is tested by a pull past the top let go after drags held still (no glide), not by a
  flick's glide, whose length depends on the frames the machine gives the flick;
- the drag's margins hold with 24 runnable tasks on the 16 cores (Chrome then: 0.64 frames a
  display frame, waits of 51 ms, the first frame in 21 ms): above 0.25, under 400 ms, under 250 ms.

10 of 10 in Firefox and 10 of 10 in Chrome at load 23 to 28 (the catalog rebuild): drag in Chrome
0.66 / 0.71 / 0.86 frames a display frame, waits 32 / 35 / 51 ms, first frame 10 / 20 / 21 ms; in
Firefox 0.93 / 1 / 1.04, 18 / 28 / 32 ms, 2 / 4 / 16 ms. Every pull settled at the page's top.
