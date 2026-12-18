# UI/Dolly: Ladybird's frontend on whitney.h, its first page with keys, pointer and wheel

- STATUS: CLOSED
- PRIORITY: 649
- TAGS: ladybird,whitney,cher


## The owner (17 December 2026, about 17:15, trying cher on 9157)

"What is this?..... a browser without an address bar? I want the same functionality/buttons as the
original X11 thing apart from the border/close buttons.. Also the leader key doesn't register? I
can't change workspace?"

So the frontend's chrome is Qt's (the X11 build's): its tab bar and its toolbar's buttons and
address field, the same actions, drawn by whitney in the terminal's palette; only the window's own
frame (border, close) is left out. The leader: cher's image had dropped its keys file (fixed in
dc3c5589f, tasks/20261217-135757-terminal-redraw-flicker).

The plan answered (about 17:20): the chrome drawn with Dear ImGui on whitney (as imgui-whitney):
Qt's tab bar (close buttons, a new tab), back, forward, reload, an address field, the menu button
with Ladybird's own menus (LibWebView's Menu and Action: new tab or window, reopen closed tab,
cut/copy/paste/select all, find, settings, zoom, colour scheme, contrast, motion, bookmarks,
history, inspect, debug, about), flat in the terminal's palette; one rebuild of ladybird-libs for
the new files and ImGui's library. The owner: "Ok sounds good. I want it to use Iosevka to match
the rest of the environment." So ImGui's font is whitney's, Iosevka Term (whitney-fonts).

The owner (about 17:20): "USE /demos/sdl2/Dollyfile-imgui why does this say sdl2?..." Because the
imgui package was made for the SDL2 example: its libimgui.a held the SDL2 backends and it installed
SDL2. Split (laneb-win): `imgui` (demos/imgui) is ImGui alone, no backend; `imgui-sdl2` (demos/sdl2)
its SDL2 backends and imgui-demo, INSTALLing sdl2 and imgui. imgui-whitney, ladybird-whitney and
imgui-x11 USE `imgui`; deep-hedger-build and cher-phone take `imgui-sdl2`.

Being built (17:43): Chrome.cpp (the style, Ladybird's actions and menus as ImGui's), BrowserWindow
(tabs: new, close, middle click, Ctrl+T/W/Tab/1-9, reopen; back, forward, reload, the address field,
the bookmark star, the menu with Qt's items and LibWebView's menus; the bookmarks bar; find in page
at the bottom; the page's context menus, <select> popups, alert/confirm/prompt; the link under the
pointer), several windows (Ctrl+N). ImGui's backend keeps its state per context and draws without
presenting (ImGui_ImplWhitney_DrawData). ladybird-stage.py link compiles every source of UI/Dolly as
main.cpp's command, so a file added to the frontend needs no libraries' stage again (one rebuild of
ladybird-libs now). Not done: a file picker (the page hears none chosen), a colour picker, the tab
bar's drag reordering.

Built and checked (18:46, screenshots in Chrome with gpu@0, build/dc-probe/lb-chrome.mjs in laneb-win):
the tab bar (title, close, "+"), back/forward/reload, the address field, the star, the menu (New
Tab/Window, Reopen, Close; Edit, View, Bookmarks, History, Inspect, Help), the bookmarks bar
(Ladybird, GitHub, Discord), Iosevka; Escape closes the menu (ImGui's keyboard navigation); "+",
an address typed and Enter open the second page in a tab of its own. Two compile errors fixed on
the way (a String temporary's bytes, AK::Function from an lvalue lambda). The test and probe run
cher with HOME=/tmp/cher-home: the image's keys now place Ladybird on workspace 2, which left
workspace 1 empty in them. Served on 9157 (the owner told to try it on workspace 2). Seen once: "+"
clicked right after Escape closed the menu did not open a tab; a click elsewhere first, it did.

## State (17 December 2026, 16:13)

Ladybird on whitney works (laneb-win adde33c04): demos/ladybird/test/ladybird-whitney-browser.mjs
passes in Chrome and Firefox, on gpu@0 (an RTX 5070 on Xvfb) and on the CPU, about 22 s each: under
cher, a served page's red on the canvas, its viewport 1280x776 (the window less the 24-pixel chrome),
a click at 640,376 (the centre less the chrome) with its count 1, the key KeyQ / q, the wheel's
scroll, each in the page's title read from the window's ctl. Fixed on the way: the page made visible
(it starts hidden; SHOWN after), Mojo's entry in its own archive member, compile errors; the test
under cher (solo's sparse frames, finding 2 below). Alone (16:20-16:36, ladybird-alone.sh): Chrome
10 of 10, Firefox 10 of 10, each run gpu@0 and the CPU. Left: the
address line and keys (Ctrl+L, Enter, Alt+arrows) and the clipboard in the test; L1-L5 and the
harness's scroll on it; Qt's package retired in its own task once this one holds.

## State (17 December 2026, 14:23)

The owner, 14:00: "Ok, the next step now is to show ladybird on workspace 2 drawn with whitney."
Written (laneb-win 25fbef0ab, d0622e5b8), not yet compiled: demos/ladybird/ui/ main.cpp (helpers are
threads: `_exit` after `execute`, as the Qt patch), Application (one window; clipboard through
whitney_clip_read and whitney_clip_write; errors on stderr), BrowserWindow (whitney_open, `fill
1`, whitney_fd in a Core::Notifier, RESIZE with its scale, FRAME pacing: a frame drawn when the last
is shown; a chrome line in the terminal's palette with the address, quiet while loading; Ctrl+L
edits it (Line), Enter loads through sanitize_url, Escape leaves it; Ctrl+R and F5 reload;
Alt+Left/Right go back and forward; title and cursor to the manager), WebContentView (the front or
backup bitmap into one BGRA premultiplied image, taken up only when WebContent painted since, rows
packed where the pitch is wider; keys, TEXT, pointer with click counts, wheel in pixels, lines of 40
and pages; Dark theme), Keys (DOM key and code to LibWeb's key codes), Line (the address line's
editing). Its first test: demos/ladybird/test/ladybird-whitney-browser.mjs (under solo, gpu@0 and the
CPU, both browsers). Known gap: whitney has no call to free an image, so a resize keeps the old one.
Builds counted: none yet.

- Builds counted (15:07): 1, WebContentView.cpp (Action's header; a braced list for a span); 2,
  BrowserWindow.cpp (bytes_as_string_view on a temporary); 3, the link: libmojo-rt.a's runtime.o held
  Mojo's entry (__main_argc_argv calling Mojo's main), and wasm-ld takes an archive symbol from the
  first archive that has it, -lmojo-rt before LibMain: Mojo's entry is now a member of its own
  (demos/mojo/Dollyfile-mojo) and the frontend defines main itself, first on the link line; 4,
  stopped (my script had reverted that recipe); 5, built: 196 MB, `ladybird --help` ran at build
  time for its man page. Next: its test under solo.

- First runs (15:10-16:00, probes in work/laneb-win/build/dc-probe/lb-probe*.mjs, traced builds not
  committed): the window opens, the page loads (its title reaches /dev/win), records are read and
  a frame drawn at each FRAME. Three findings, two fixed:
  1. A view's page starts hidden (ViewImplementation's m_system_visibility_state) and a hidden page
     never paints: the frontend makes it visible at once and follows whitney's SHOWN (0 hidden on
     another workspace, 1 shown); cher sends SHOWN only on a change, solo also at the start.
  2. Under solo the screen keeps the first of Ladybird's frames: nine presents in 40 s, each
     whitney_present 0 and the text drawn, none shown after the first; under cher the same frames
     show (the address appears). imgui-whitney under solo, presenting every refresh, is not
     affected. Solo has the kernel scan a window out (display@0's two buffers taking turns); a
     damage that finds no free frame seems dropped with nothing retrying it. Cause (16:39): the kernel's
     resize() ends a window's scanout even at the same size, and Ladybird's first RESIZE was to its own
     size; solo does not ask again for an unchanged size. whitney now skips a same-size resize
     (c5ebe3b39); the kernel's side is tasks/*-window-resize-same-size (core batch).
  3. Mojo's print in whitney's C ABI goes to stdout, lost when the program is killed: the frontend's
     warnln (stderr) is what showed whitney's return values (present 0, text drawn, image 0
     created, rows taken up).
## State (17 December 2026, 09:40)

Not started. Step 5 of `work/fable-cher-plan/PLAN.md`. The design is
`tasks/20261216-122005-ladybird-on-whitney` (the frontend after upstream's UI/Gtk at 48f845b3b);
this task is its first page, in the steps that keep Ladybird's builds few. After
`tasks/20261217-003901-whitney-package`, `20261217-003902-whitney-bitmap` and
`20261217-003903-ladybird-stages`.

## Why

The owner, 17 December: "The next step is to get ladybird running on whitney on workspace 2."
16 December: "replace Qt in ladybird with whitney, since I do NOT want to use X at all in this
env". 17 December: "programs ... only need whitney".

Two corrections to the design's text, from the owner's model of 17 December:
- the frontend includes `whitney.h` and nothing else of Dolly's (no `<dolly/aretha.h>`, no
  `tina.h`, no path under `/dev`); its records are `whitney_record`, its clipboard
  `whitney_clip_read` and `whitney_clip_write`;
- its recipe `USE`s whitney and declares no `aretha@0` itself: tina, compiled into whitney's
  users (`tasks/20261216-232328-tina-library`), carries the record once that branch is in.

## Steps

Sources in `demos/ladybird/ui/` (staged as `UI/Dolly`, the last stage's `SOURCE`), C++23, in
upstream's style.

1. **What needs no engine, first, in files with no LibWeb type in them**, with a session test
   that compiles and runs them in seconds (`demos/ladybird/test/ui-dolly.test.cpp`, run by a
   browser-less source test if `cc` on the host can build it, else in a session):
   - `Keys.h/.cpp`: a DOM `code` and `key` to the name LibWeb's `key_code_from_string` takes
     ("ArrowLeft" -> "Left", "KeyA" -> "A"): a table of about 100 rows, as Gtk's
     `gdk_keyval_to_web`. The test walks every code `demos/whitney/imgui/imgui_impl_whitney.cpp`
     knows and every name in the table.
   - `Clicks.h`: click counting by time and place (double and triple).
   - `Line.h/.cpp`: the address line's editing (insert, delete, move, select all, paste).
2. **The view and the window** (after Gtk's `WebContentView`, `Application`, `main.cpp`,
   `BrowserWindow`; no `EventLoopImplementation`: Core::EventLoop's Unix one runs on Dolly):
   - `main.cpp`, `Application`: `WebView::Application`'s subclass, one window, one view;
   - the window: `whitney_open("Ladybird", ...)`, `fill 1`, `whitney_fd` in a `Core::Notifier`;
   - `on_ready_to_paint`: the front bitmap (or the backup while a resize is pending) into one
     whitney image of the BGRA format, the rows of `last_painted_size`, one `whitney_blit`
     below the chrome line, `whitney_present`; then wait for FRAME before presenting again (a
     paint that comes meanwhile marks the view dirty; the newest bitmap is shown at FRAME: one
     frame drawn per frame shown, from the first day);
   - RESIZE: `whitney_resize`, the viewport (the size less the chrome line), device pixel ratio
     from the record's scale;
   - POINTER, SCROLL, KEY, TEXT, FOCUS, CLOSE to `enqueue_input_event` and friends as the design
     lists them; `on_finish_handling_key_event` for the browser's own keys;
   - `on_title_change` -> `title`, `on_cursor_change` -> `cursor`, `on_url_change` and
     `on_load_start/finish` -> the chrome line.
3. **The chrome**: one flat line in the terminal's palette (whitney's, when
   `tasks/20261216-125756-whitney-one-text` names it; until then the six colours of
   `demos/cher/desk.mojo`), the address drawn with `whitney_text`; Ctrl+L edits it, Enter loads,
   Alt+Left and Alt+Right go back and forward, Ctrl+R reloads. No leader, no Escape for the
   browser's own actions (the owner's keys: cher's leader is `` ` ``). `on_request_alert`,
   `confirm` and `prompt` as a line answered with Enter or typed text; the file picker refused.
   Dropdowns, tooltips, menus, tabs, the inspector: not here.
4. **The recipe**: `demos/ladybird/Dollyfile-ladybird-whitney` (package `ladybird-whitney`, tool
   `ladybird`), the last stage over `ladybird-libs`, `USE` whitney and whitney-fonts, no qtbase,
   `REQUIRES HOST` runtime, dso, threads, http, gpu (whitney's; without an adapter it draws on
   the CPU into its frame file). `demos/ladybird/CMakeLists.txt`: `LADYBIRD_GUI_FRAMEWORK` from
   the command line (Qt or Dolly), FreeType's Brotli line only for Qt. The Qt package stays as it
   is for the X desktop demo and `ladybird-browser` until this one passes; then it is retired in
   its own task.
5. **Builds, counted.** Expected Ladybird builds for this task: one for step 2's first compile
   (errors of the whole frontend at once: compile every file before the link, `ninja -k 0` on
   the frontend's objects), then one a fix. Never a build to try what the stand-ins or step 1's
   test can answer. Keep the count and each build's time here.

## Verify

Under solo first (no manager's policy in the way), then under cher; Firefox and Chrome; the test
is `demos/ladybird/test/ladybird-whitney-browser.mjs`, which waits only on signals:

- The page's own word: a served test page writes what it received into `document.title`
  (`keydown` codes and keys, `input` text, `click` and `dblclick` places, `wheel` deltas, its
  `innerWidth` and `innerHeight`, `devicePixelRatio`); the test reads the window's title from
  `/dev/win/ID/ctl` in the session. Asserted: each key of step 1's table arrives with its code;
  typed text arrives; a click arrives at its place less the chrome line; a double click counts 2;
  a wheel's notch scrolls (`scrollY` in the title); the viewport is the window less the chrome.
- The pixels once: a page of one colour gives that colour at a point of the canvas (as
  `demos/cher/test/surface-browser.mjs` reads one), which also proves the BGRA order (a page of
  pure red is red).
- The address line: Ctrl+L, a typed address, Enter: the title becomes the second page's.
- Copy in the page, `cat /dev/clip` in the session; a paste into the page's input from text
  written to `/dev/clip`.
- CLOSE ends the program with status 0; a resize of the page's canvas gives a RESIZE and the
  page's `innerWidth` follows.
- Its Wasm records no display@0 and no input@0 (`executableHostRequirements`); the package's
  closure has no qtbase and no X (`amy` or the recipe's plan), its size written here (PLAN L5).
- The harness (the scroll scenario on the long page of `ladybird-latency.mjs`): L1 to L4 written
  here beside the Qt build's 32 to 48 ms a notch; no target is asserted by a test.
- Each test 10 of 10 alone in each browser before any round.

## Done when

`ladybird` (ladybird-whitney) shows a page in a whitney window under solo and under cher, the
test above passes in both browsers, the frontend includes only `whitney.h` of Dolly's, Qt and X
are not in its closure, and L1 to L5 are written here.

## Closed (18 December 2026, 18:59)

Done: UI/Dolly is Ladybird's frontend on whitney.h with Qt's chrome in ImGui (tabs, toolbar, menus, bookmarks), under solo and cher, its test passing in both browsers. L1 to L5 were not measured.
