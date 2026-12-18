# Ladybird on whitney: a Dolly frontend in place of Qt, no X

- STATUS: CLOSED
- PRIORITY: 650
- TAGS: ladybird,whitney

## The owner (17 December 2026, 09:32)

After the drag on imgui-whitney (Firefox 55 frames/s against SDL's 33): "This is a lot better. The
next step is to get ladybird running on whitney on workspace 2." So this is the next step, in cher's
image (demos/cher/Dollyfile-cher: the terminal on workspace 1, this browser on 2, nothing of SDL or
X); its first steps are planned by Fable (work/fable-cher-plan/) before the work starts.

## The owner (17 December 14:00)

"Ok, the next step now is to show ladybird on workspace 2 drawn with whitney." After the one core
(aretha-one-core) passed with and without an adapter and the whitney package was built. Work order
from here: whitney-bitmap step 3 (BGRA premultiplied images, written, then tested), ladybird-stages
(libraries' stage, then the frontend's), ladybird-ui-dolly, cher-ladybird.

## The owner on the plan (17 December 09:52)

"sounds good. I want it implemented." With one rule: all device code through Mojo's DeviceContext, one
core on GPU or on the CPU with SIMD, accelerators by implementing a DeviceContext
(tasks/20261217-005156-aretha-one-core, before the plan's step 3, whose upload is written on it).

## Plan (Fable, 17 December 09:40; plan.md beside this file)

The first steps, each judged by the harness's numbers, as tasks: 20261217-003101-feel-harness,
-003901-whitney-package, -003902-whitney-bitmap, -003903-ladybird-stages, -003904-ladybird-ui-dolly,
-003905-cher-ladybird; then cher's own costs (-003102, -003103, -003104, -003107, -003108).
Corrections to the design below: the frontend includes `whitney.h` alone (not `<dolly/aretha.h>` or
`tina.h`); its recipe `USE`s whitney, not `libdolly-aretha`, and declares no `aretha@0` itself (tina,
compiled into whitney's users, carries the record: tasks/20261216-232328-tina-library); the clipboard
is `whitney_clip_read` and `whitney_clip_write`, which whitney forwards to tina.

## State (16 December 2026, 22:03)

Not started: the design below; first a frontend that shows one page and takes keys and the pointer.
It starts after `tasks/20261216-125756-tina-h`: the frontend's records are `<dolly/aretha.h>`'s
(`dolly_aretha_record`, which `whitney_record` then is) and its clipboard is `tina.h`'s, so it holds
no copy of aretha@0's protocol and no path of its own (`tasks/20261216-124202-modular-host-modules`).

## The owner (16 December 2026, 21:15)

"My idea was to replace Qt in ladybird with whitney, since I do NOT want to use X at all in this env,
only aretha and the mojo stack." The owner's day (cher, tasks/20261215-135440-minimal-desktop) puts a
browser on workspace 2; this is that browser.

## Design

Ladybird keeps its engine (LibWeb, painted by WebContent into shared bitmaps) apart from its
frontends (UI/Qt, UI/AppKit, UI/Android; LibWebView's ViewImplementation, and the headless view
behind `--headless`). Dolly's port builds UI/Qt (demos/ladybird/CMakeLists.txt,
LADYBIRD_GUI_FRAMEWORK Qt). A frontend of Dolly's own, UI/Dolly, in C++ on whitney's C ABI
(demos/whitney/whitney.h):
- a whitney window (whitney_open), its descriptor (whitney_fd) a notifier in Core::EventLoop;
- each painted bitmap of the view into a whitney image (whitney_image_rows), shown with whitney_blit
  over the damage (whitney_present), at the window's size (RESIZE: the view's viewport);
- records to LibWeb, by `<dolly/aretha.h>`'s names: `DOLLY_ARETHA_KEY` and `_TEXT` as key events,
  `_POINTER` and `_SCROLL` as mouse and wheel events, `_FOCUS`, `_CLOSE`; the cursor as a
  `cursor WORD` line (`whitney_command`);
- a flat line of chrome drawn with whitney_text: the address (Ctrl+L), back and forward by keys,
  the terminal's palette, no rounded corners (feedback: the owner's UX anchor is Neovim's);
- the clipboard through `tina.h` (`tina_clip_read`, `tina_clip_write`), not a path of its own.
Its recipe `USE`s `libdolly-aretha` and tina, declares `aretha@0`, and installs no display@0 or
input@0 package: the browser's build does not depend on those modules' headers.
Qt (qtbase) and the X server leave the browser's closure: a smaller image, shorter builds, and no
Xsdl hop between a key and the page.

## What a frontend asks of the stack (read 17 December 2026 at the pinned 48f845b3b)

The model is upstream's own **UI/Gtk** (2026, 21 files, 3,366 lines), not UI/Qt (45 files, 14,786):
main.cpp, Application, BrowserWindow, Tab, WebContentView (the `WebView::ViewImplementation`),
Events (the input mapping), Dialogs, Menu, EventLoopImplementationGtk. UI/Dolly keeps that shape
and drops what Gtk needed for its own loop: Core::EventLoop's Unix implementation already runs on
Dolly, so whitney's descriptor (`whitney_fd`) is a `Core::Notifier` and EventLoopImplementationGtk's
269 lines have no counterpart.

The view (WebContentView, 337 lines in Gtk):
- `on_ready_to_paint`: show `m_client_state.front_bitmap.shared_image_buffer->bitmap()`, BGRA8
  premultiplied, `pitch()` bytes a row, `last_painted_size` wide and high (the backup bitmap while
  a resize is pending). aretha's frames are RGBA with red in the low byte (tina.h), so the bytes
  change order once: in whitney's blit, if `whitney_image_rows` takes a BGRA source, else per row.
- `viewport_size()`: the window's size from RESIZE less the chrome line; `to_content_position` and
  `to_widget_position` subtract and add the chrome's height; device pixel ratio 1.
- input, by `enqueue_input_event`, from aretha's records (`<dolly/aretha.h>`):
  KEY (PRESS, RELEASE, REPEAT; SHIFT, CONTROL, ALT, META; the DOM key, code and text) to
  `Web::KeyEvent` {KeyDown/KeyUp, KeyCode, modifiers Shift/Ctrl/Alt/Super, code_point = the text's
  first, repeat}; LibWeb's `key_code_from_string` takes its own names ("Left", "A"), not DOM codes
  ("ArrowLeft", "KeyA"), so the frontend keeps a table of about 100 DOM codes, as Gtk's
  `gdk_keyval_to_web` maps keyvals. TEXT (committed text) as key events with code points.
  POINTER (MOVE, PRESS, RELEASE; buttons) to `Web::MouseEvent` {MouseMove/Down/Up, position, button,
  buttons, modifiers, click_count: the frontend counts clicks by time and place}. SCROLL to
  MouseWheel with `wheel_delta_x/y`. FOCUS to `set_has_focus`; losing it, a MouseLeave. CLOSE ends.
  `on_finish_handling_key_event` gets the keys the page did not take: the browser's own (Ctrl+L,
  Alt+Left/Right, Ctrl+R, Ctrl+W).

The callbacks to answer first (Gtk answers 30 of `ViewImplementation`'s 60): `on_ready_to_paint`,
`on_title_change` (a `title` line), `on_url_change` and `on_load_start/finish` (the chrome line),
`on_cursor_change` (a `cursor` line), `on_request_alert/confirm/prompt` (a line in the chrome,
answered with Enter or typed text), `on_request_file_picker` (refused: no dialogs yet),
`on_request_select_dropdown` (a list drawn in the window), `on_close`. Tooltips, the colour picker,
fullscreen, menus and the inspector come after the first page.

What that asks of aretha, tina and whitney (the owner: Ladybird's needs are a foundation for
tina's calls): everything is there already but one thing.
- A window with a title, a size, resizes and close; frames by rows and damage; pacing by FRAME and
  SHOWN: aretha@0's ctl lines (`title`, `size`, `damage`, `cursor`, `fill`) and records, tina.h's
  open, resize, rows, damage, read; whitney's open, image, blit, text, present.
- The clipboard as text: tina_clip_read and tina_clip_write.
- New: a BGRA, premultiplied source for `whitney_image_rows` (Ladybird's, Skia's and most
  toolkits' native order), so no frontend swaps bytes per frame. A small change in whitney's
  abi.mojo; the first thing to build when the work starts.
- Not asked: menus, dialogs or file pickers from the system; the frontend draws its own.

## Done when

`ladybird` opens a page in a whitney window under wm (cher) and under solo, keys and the pointer
work, Qt is not built for it; its browser test passes in Chrome and Firefox; key to light measured
against the Qt build's.

## Closed (18 December 2026, 18:59)

Done: Ladybird runs on whitney under cher and solo, no Qt and no X, keys, pointer, clipboard, file inputs through adele and (18 December) a page's fullscreen; its test passes in both browsers on the GPU and the CPU. Its key-to-light figure against the Qt build was not taken: the owner's environment has no Qt or X.
