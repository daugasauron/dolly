# Ladybird reasonably stable on Qt: crashes fixed, tabs, the showcase videos, then Dolly inside Ladybird inside Dolly

- STATUS: CLOSED
- PRIORITY: 250
- TAGS: ladybird,owner

The owner (2026-11-25): "Ladybird is the main focus. When I tried it a lot of things just crashed
it.. it's a great start I want it in Qt and with as many fixes as possible so it's reasonably
stable. I want to be able to have multiple tabs etc. Ideally watch the demo videos in the dolly
page, and the end goal (if reachable) to run dolly inside ladybird inside dolly."

Known so far:
- Qt: `20261125-043324-ladybird-frontend`, `feature/qt`.
- Tabs: on Dolly one WebContent runs at a time, because LibWeb's state is per process. The per-thread
  conversion the Ladybird agent prepared for Workers (`20261125-004827-ladybird-workers`, on
  `port/ladybird`) is the same work tabs need.
- The showcase videos are on slopshare.dev under `/v0.1.8/agents/videos/` with
  `access-control-allow-origin: *`: 46 MP4s, 594 MB, H.264 1920x1080 at 30 fps. They need
  LibMedia's FFmpeg decoding in Dolly, fast enough, and an audio sink on `audio@0` where they
  have sound.
- Dolly inside Ladybird needs LibJS's WebAssembly with memory64, shared memory and atomics,
  Workers, cross-origin isolation, and enough speed to be usable. Not measured yet.

## Done when

In Chromium and Firefox, on the page and on X, on Qt, each by a browser test:
- A crawl of the CORS sites with clicks, scrolling, typing, back and forward, zoom and resizing
  ends with no crash; every crash it found is fixed or filed with its cause.
- Three tabs, each with its own site, switch and load independently.
- A showcase video plays at its frame rate, or the task records the measured rate and what limits it.
- Dolly inside Ladybird inside Dolly boots to a shell, or the task records, measured, what is
  missing and what it would take.

## Handoff to the Ladybird agent (2026-11-25 21:50)

From here on `demos/ladybird/ladybird-fixes.patch` is the Ladybird agent's. At the handoff
(`feature/ladybird-desktop` at the commit that adds this section) it holds seven fixes. Each applies
with `--fuzz=0` on the pin after `ladybird-dolly.patch` and runs through the staging with its
thread-local pass. They are described in the sections below. Only the first four were built (the Qt
build took the patch at `7ba528d9d`).
1. LibWasm gap 9: no 8 GiB reservation for a 32-bit memory where compiled code cannot run.
2. LibWasm gap 10, option (b): direct threading only where musttail holds.
3. History: the replace and push step assertions dropped, as upstream since 394312ab5a.
4. Media controls: the big play symbol's icon passes its press to the circle.
5. Media: `preload="none"` waits for play before the fetch and the decoders.
6. `Threading::Thread::try_start()`; the video and audio producers use it, so a decoder thread that
   cannot be created fails its media element, not the browser.
7. History: the target step normalized again where two assertions stood, as upstream since
   5aac297558.

Open crashes, by cause:
- **Descriptors, EMFILE.** AnonymousBuffer files pile up to the 1024-entry table, about 13 minutes
  into the crawl, at git-scm.com or htmx.org. The Ladybird agent's AnonymousBuffer-as-memory
  change addresses it; recrawl once it is built.
- **The thread budget on X.** Ctrl+T, and a restart soon after a quit: `IPC::TransportSocket`'s
  thread does not start (`Thread::start`, threads@0's 64). A second WebContent's threads do not fit
  beside the first browser's 40; an old process's threads still count when the new one starts.
  That is the port's tabs work.
- **The test slot's memory cap.** The Chromium and Firefox tabs that died on X reached 5.4 and
  5.6 GB in their largest process against the slot's 6 GB, the Chromium one at a restart. That
  belongs to the large-program-memory task.
- **Firefox, "too much recursion"** at www.typescriptlang.org, once, at bc741e51b. It did not come
  back at e998013ce. To watch.
- **To confirm on a build with the patch:** fixes 5 to 7 above (the agents page, three cards in
  turn; the react.dev forward crash).

How to run:
- **The crawl:** `[WHERE=page|x] [DOLLY_BROWSER=chromium|firefox] [SITES=url,url] node
  demos/ladybird/test/ladybird-crawl.mjs`.
  - 23 CORS sites, each with load, the wheel, Page Down/End/Home, three clicks, the site again,
    Tab+Enter, back/forward/back, Ctrl+F and typing, zoom, resize. Then a tab and a restart.
  - About 20 minutes a run.
  - Crashes go to `build/ladybird-crawl-evidence/WHERE-BROWSER.json`, with each one's console
    trap, terminal tail and a picture.
- **The four runs, one after another:** `work/ladybird-desktop/build/ladybird-desktop-evidence/bin/crawl-all.sh`.
- Helpers in that `bin/` (scratch, not committed):
  - `rss-sampler.py UNIT OUT WHERE=x DOLLY_BROWSER=…`: the tab's memory every 5 s while a unit runs.
  - `get-program.mjs` and `get-symbols.mjs`: the package's program and its symbol map out of a
    session. A trap's `wasm-function[N]` is line N of the map.
  - `data-string.py MODULE 13 OFFSET`: a VERIFY's message from the i64 constant before its call.
    13 is `__wasm_init_memory`.
  - `crawl-fdprobe.mjs` and `fd-curve.py`: the descriptor curve, with a probe build.
  - `video-probe.mjs` and `agents-video.mjs`: presented frames of a video, on a page of its own or
    on the agents page.
  - `wasm-bench.mjs`, with `../probe/` (memory32.html, recursion.html, bench.html): gaps 9 and 10.
  - `tailcall-check.mjs`: option (a)'s check in a session.

## Crawl (`feature/ladybird-desktop`, `demos/ladybird/test/ladybird-crawl.mjs`)

The crawl covers 23 CORS sites from `20261124-220902-ladybird-app`; svelte.dev and the HTML
specification are left out. Each site gets:
- load;
- the wheel; Page Down, End and Home;
- three clicks in the page;
- a link by Tab and Enter; back, forward, back;
- Ctrl+F and typing;
- zoom in, out and back;
- resize: the page's viewport, or on X a maximize toggle.

At the end it opens a second tab, closes it, then quits Ladybird and starts it again. A crash is a
trap in the page's console, or on the page Ladybird's window gone. The crawl keeps the site, the
step, the stack and the terminal's last lines, starts Ladybird again and goes on.

First run: page, Chromium, the `5436ab30e` package, 14:00. The cache was removed before each restart
so the second-start crash would not repeat. 13 crashes, two causes:
- **A second `request_started` for one request** (12 crashes):
  - Message: "VERIFICATION FAILED: m_fd == -1 at Libraries/LibRequests/Request.cpp:76", in
    `Request::set_request_fd`, called from `RequestClient::request_started`.
  - The stack is the same each time (wasm-function 670, 671, 68069, 68158, 68159, 259918, 68202).
  - Sites: lilianweng.github.io (the clicks); the loads of www.w3.org, nextjs.org, bun.sh,
    www.typescriptlang.org, rust-lang.org, git-scm.com, htmx.org, getbootstrap.com, brew.sh,
    jekyllrb.com and the Wikipedia API; the second start with a cache.
  - Cause: `5436ab30e`'s pipe, made with the response. With the Ladybird agent (its crash fix).
- **A second tab** (Ctrl+T):
  - Message: "VERIFICATION FAILED: !s_the at Libraries/LibWeb/Platform/EventLoopPlugin.cpp:23".
  - Cause: a second WebContent in the one process. That is the tabs work; a stop-gap was asked
    for.

No crash: slopshare.dev, danluu.com, karpathy.github.io, lite.cnn.com, choosealicense.com,
hypermedia.systems, ladybird.org, tc39.es, react.dev, docs.github.com and pages.github.com, each
46 to 59 s for all its steps. The crawl runs again once the crash-fix package lands: on the page
and on X, in both browsers.

## The crawls on 1de256e11 (26 November, afternoon)

On the page: Chromium 23 sites and no crash, Firefox 23 and no crash. On X (the desktop image, the
crawl's WHERE=x, on f7369734a): Chromium 23 and no crash, Firefox 23 and no crash.

## The crawl on a1857fe71 (26 November, 09:40)

On the page, the 23 sites with their clicks, keys, zoom, a tab and a restart: Chromium 23 sites and
no crash, Firefox 23 sites and no crash, typescriptlang.org included (the first clean run of both).
The app, window, headless and amy tests pass in both.

## The owner's stale view, not reproduced; the current site's bookmark (26 November)

The owner (`20261125-221211-stale-view`, b8be75569 on 9065, Chrome): Ladybird just started at its home
page, a click on CNN Lite's bookmark; the tab and the loading state followed, the view kept
slopshare.dev. Measured with `build/ladybird-evidence/bin/first-click.mjs` (the image opened afresh
each run, the click the first action, CNN Lite's white page with its text wanted within 30 s, the
pointer left on the tab bar), 106 runs, every one shown within 1 to 10 s:
- Chromium and Firefox, the click 3 s after the home page, at once, or 20 s after;
- 1440x900 at two device pixels to a CSS pixel; headed Chrome under Xvfb;
- the owner's server on 9065 (b8be75569's packages), the click 1 to 1.5 s after the window appears,
  the machine at load 40 to 47 (the round's builds and 12 busy loops).

Also no stale view in 130 navigations between pages of one colour (typed, links, back and forward),
70 among the bookmarks and sites after a scroll each, and 66 with the page resized before each
(`bin/stale-view.mjs`). Read in the compositor: a frame queued while a present waits for its
acknowledgement is kept and presented after it, and a reallocation presents the current frame again.
The app test's first action is now the owner's case.

A render-blocked page that is never asked to paint again keeps the page before it on the screen,
its loading done and its title and icon shown: `bin/render-block.mjs`, a green page, then a red one
blocked one way. On 9065 (b8be75569), in Chromium and Firefox, the view kept the green page for 45 s
when the red page's stylesheet never came (held) or its script removed its body (bodyless); a
stylesheet that failed (404, or another origin without CORS headers) left the render-blocking set as
it should (red after 0.5 s). At the pin a text/html document without a body was render-blocked for 30
s even after its parser ended, and when 30 s passed nothing asked for a frame. In
`ladybird-dolly.patch`: upstream's 5cb74b66a0 (blocked by a missing body only while the parser runs),
the part of 4e62e22491 that releases an aborted document's render-blocking elements, and a frame asked
for when a render-blocked document's 30 s run out (not upstream). With it, held: red after 30.4 s
(Chromium) and 30.5 s (Firefox); bodyless: 0.5 s in both. The window test has both pages.

A click on the bookmark of the site shown (slopshare.dev's from its home page) ended Ladybird in one
run of two, Chromium and Firefox: `VERIFICATION FAILED: m_entry_list.is_empty()` (`Navigation.cpp`,
`initialize_the_navigation_api_entries_for_a_new_document`, from
`Document::update_for_history_step_application` in `ApplyHistoryStepState::process_continuations`):
a new document met a navigation that already had entries. Containment, not a cause: on Dolly the
leftover entries are cleared, with a line in Ladybird's log (`ladybird-dolly.patch`). With it, four
clicks of four in fresh sessions left Ladybird running (`bin/same-url.mjs`).

## How deep Ladybird nests before a Worker's stack ends (26 November)

Firefox's "too much recursion" at typescriptlang.org is 128 frames of
`libjs_rust::bytecode::codegen::generate_expression` calling itself: LibJS's code generator on a
deeply nested expression (the stack kept by a relay of the process Workers' reports,
`build/ladybird-evidence/bin/recursion-stack.mjs`). A Worker's native stack is a megabyte or two, and
a browser's first compiler gives each local of a function a slot of it.

`bin/depth.mjs` loads one page per depth with `ladybird --headless=text` (the SIMD package); a page
that prints nothing ended Ladybird. Before: the package. After: the same program through
`wasm-opt --coalesce-locals` in the session (233 s, 170.0 MB to 165.2 MB).

| Nesting | Chromium before | Chromium after | Firefox before | Firefox after |
| --- | --- | --- | --- | --- |
| Recursion through `forEach` | ends at 100 | 300, ends at 400 | ends at 100 | 600, ends at 1000 |
| `1+1+...` | ends at 100 | 1000, ends at 2000 | ends at 100 | 2000, ends at 4000 |
| Nested `div`s | 100, ends at 200 | 600, ends at 1000 | 300, ends at 400 | 1000, ends at 2000 |
| Nested parentheses | 1000, ends at 2000 | 1000, ends at 2000 | 200, ends at 300 | 2000, ends at 4000 |
| `JSON.parse` of nested arrays | 2000, ends at 4000 | 2000, ends at 4000 | 600, ends at 1000 | 2000, ends at 4000 |

Chromium's before varies with how much of the program its optimizing compiler has reached: in a
session that had loaded pages for a minute, `forEach` ended at 200 and `1+1+...` at 2000. Calls from
JavaScript to JavaScript pass 4000 in both, since LibJS does not recurse natively for them. Adding
`--simplify-locals` and `--reorder-locals` gave Firefox the same depths. The recipe now runs
`--coalesce-locals` after `--spill-pointers`; its package (snapshot 221.8 MB, 226.5 before) gives the
same depths as the program made in the session, the last two rows included.

Other large C++ ports (Blender, Godot, 0 A.D.) may pay the same first-tier stack cost; not measured.

## Showcase videos (measured 14:00 to 14:15, the `5436ab30e` package, on the page)

- The 45 videos of slopshare.dev/v0.1.8/agents/ are all H.264 (avc1) at 1920x1080 and 30 fps, with
  no audio track (each one's whole `moov` box read). No audio sink is needed for them.
- LibMedia plays one: local-model.mp4 in a page of the test's server, decoded by FFmpeg.
  `currentTime` follows real time and frames are dropped:
  - started by `play()`: about 13.5 presented frames a second in Chromium;
  - started by the controls bar's play button: about 10.5 in Chromium and 7 in Firefox.
- What starts it:
  - The `autoplay` attribute alone does not start it, muted or not.
  - The big play symbol in the middle shows, but a click on it does nothing.
  - The controls bar's play button (bottom left) works. The agents page uses `controls
    preload="none"`, so that button is the way in.
- What limits it is not decoding. Dolly's FFmpeg decodes this video at 203 frames a second on one
  thread and 595 with its threads (`ffmpeg -benchmark`, 20 s of it, in a default session). The rest
  of each frame costs about 70 to 95 ms: converting and scaling the 1080p picture, painting the page,
  GSK's cairo and the display's present. The profile below splits it.
- The big play symbol: a click on its triangle dispatches no click at all; nothing reaches even a
  capturing listener on the document. A click beside the triangle, inside its circle, plays, and
  so does one on the video. An SVG path on an ordinary page takes clicks (`build/` probe:
  `svg-click.mjs`), so this is the UA shadow tree's case.
  - Fix, in `ladybird-fixes.patch`: `pointer-events: none` on `.placeholder-icon` in
    MediaControls.css, so the circle under it takes the press.
  - Its case: the video probe's click at the triangle's middle (641, 439).
- `autoplay` not starting is not a bug. Ladybird blocks autoplay unless the site is allowed: the
  `autoplay` site setting in Settings.json, `enabled_globally` or a site filter, which
  `AutoplayAllowlist` checks.

### Where a video frame's time goes (profile, 21:20 to 21:30)

The desktop branch's 17:20 package (GTK front end, with its symbol map), on the page in headless
Chromium, the machine loaded by builds. A Chrome trace with V8's sampling of every Worker, that is,
of each of Ladybird's threads; wasm functions named from `/usr/lib/ladybird/ladybird.symbols`.
Milliseconds per presented frame, the self time of a function unless it says inclusive.

local-model.mp4 alone on a page, 1280 px wide, started by `play()`: 10.9 frames a second on the
page, 7.7 while traced (8 s, about 62 frames).

| thread | ms a frame | what |
|---|---|---|
| Compositor | 86 | `DrawVideoFrame` 81 inclusive: Skia's `drawImageRect` of the 1920x1080 picture into 1280x720, 69 inclusive (SkRasterPipeline's scalar code: `bilerp_clamp_8888` 40, `store_8888` 16, the pipeline's start 8, `srcover` 6, then a sprite blit 3); YUV420 to RGBA (`Gfx::YUVData::to_bitmap`, the yuv crate's scalar `yuv420_to_rgba`) 11.6. The rest of the page 5. |
| UI (GTK) | 8 | GSK, cairo and gdk-dolly's present |
| decoder | 3.5 | FFmpeg and `Gfx::YUVData::create` |
| WebContent | 2.5 | the page's display list |

slopshare.dev/v0.1.8/agents/, "Pi on a local model" (about 600 px wide among the 45 cards)
started by its controls bar: 1.0 frames a second as it starts, 3.7 while traced (6 s, about 22
frames, before the 18 s crash). Its picture was black in the screenshot at 00:20.

| thread | ms a frame | what |
|---|---|---|
| WebContent | 89 | the whole page laid out again for each frame, 54 inclusive (block, grid, flex and SVG of every card), and its display list recorded, 30 |
| Compositor | 93 | the video 24 inclusive (YUV to RGBA 12); the rest of the page about 69, mostly layers drawn back (`SkCanvas::restore`, 56 inclusive) with a `swap_rb` stage on each pixel (26): a layer whose channel order is not the surface's |

What would reach 30 frames a second (33 ms a frame on each thread), smallest first:
- Draw the opaque frame as opaque (`kOpaque_SkAlphaType`): no `srcover`, no destination read.
- Convert at the size it is drawn: converting 1920x1080 and then scaling it costs 81 ms; converting
  into the 1280x720 box (libyuv's scaling and I420 conversion, or FFmpeg's `sws_scale` to that
  size) leaves Skia a 1:1 sprite blit, about 3 ms here.
- Skia's raster pipeline with SIMD: on wasm it is `SKRP_CPU_SCALAR` (its vector paths are SSE,
  AVX, NEON and LoongArch), so `-msimd128` alone does not reach it. Measured outside Ladybird next.
- On a page with more than the video: repaint the video's box only (the compositor replays the
  whole display list, and WebContent lays out the whole page, for each video frame: the controls
  bar's time is new text), and give layers the surface's channel order (no `swap_rb`).
- The present is 8 ms of a frame here; Qt's (qpa-dolly, `71530551d`) is about 7 at 1920x1080.

## Crawl on `e998013ce` (19:00 to 20:28; each helper its own LibWeb)

| run | crashes |
|---|---|
| page, Chromium | EMFILE at git-scm.com, now at LibGfx/SharedImageBuffer.cpp:75 |
| page, Firefox | EMFILE at htmx.org, the same place |
| X, Chromium | one VERIFY at react.dev's "forward"; then the Chromium tab itself died after the last site |
| X, Firefox | none |

- Ctrl+T no longer ends Ladybird, and Firefox's "too much recursion" at www.typescriptlang.org did
  not come back.
- The X, Chromium VERIFY: `ak_verification_failed` in
  `Web::HTML::ApplyHistoryStepState::process_continuations()`, from `signal_progress()`, named by
  the package's symbol map. It is another history race: the steps that let a synchronous
  navigation jump the traversal queue (`m_paused_apply_history_step_state`,
  `m_pending_sync_nav_promise`). Upstream reworked them after the pin (e61a91c017 "Keep session
  history coherent when navigations jump the queue").
  - Which assertion failed comes from the call site's bytes (the i64 constant handed to
    `ak_verification_failed`) and the data segments `__wasm_init_memory` places
    (`build/` script `data-string.py`): "old_ref_count > 0 at AK/AtomicRefCounted.h:29".
  - So it is a ref() of an object already freed, inlined into `process_continuations` right after
    an atomic increment: a use-after-free in the queue-jumping steps. It is not the sync
    navigation's Core::Promise, which is RefCounted, not AtomicRefCounted; the rest of the stack
    was lost.
  - Upstream rewrote those steps after the pin across several commits. No minimal fix yet.
  the package's symbol map.
  - It comes back on the page, 2 times in 3 (www.w3.org, react.dev, nextjs.org, react.dev; the
    crash at react.dev's "forward"), where the terminal shows it.
  - The message: "VERIFICATION FAILED: m_target_step ==
    m_traversable->get_the_used_step(m_step) at Libraries/LibWeb/HTML/TraversableNavigable.cpp:1160",
    or the same at :1274 in `enter_waiting_for_non_changing_jobs()`.
  - Something that happened while the step waited (here a navigation that jumped the queue) left
    the target step unused.
  - My first reading of the X call site's bytes ("old_ref_count > 0") was wrong: I took the
    constant after the reported offset.
  - Fix, in `ladybird-fixes.patch`: both assertions become `m_target_step =
    m_traversable->get_the_used_step(m_step)`, as upstream has them since 5aac297558 "Keep child
    navigable history updates coherent" (2026-06-14, the day after the pin).
  - Its case: that four-site crawl on the page.
- The tabs that died on X:
  - The Firefox crawl's tab (bun.sh, the 17:00 run) is the test slot's memory cap. The 20:05 X,
    Firefox run, sampled every 5 s, reached 5,617 MB in its largest Firefox process (median 3,389)
    against the slot's 6 GB, and lived. That belongs to the large-program-memory task.
  - The Chromium tab at the X, Chromium run's end is to measure the same way.
  - The Chromium tab on X (21:30 run, sampled the same way) died 5 s after Ladybird's own crash at
    git-scm.com, while Ladybird started again. That crash was `ak_trap` in ImageDecoder's
    `async_decode_image` from `SharedResourceRequest::handle_successful_fetch`, the
    descriptor exhaustion again.
    - The largest Chromium process was at 5,378 MB (median 4,185) against the slot's 6 GB.
    - The old Ladybird's memory was not yet given back when the new one started.
    - So it is the cap too, and the crash that led to it is the EMFILE that the AnonymousBuffer
      change ends.
- Not in this list: the EMFILE fix (AnonymousBuffer as memory, the Ladybird agent's combined build)
  and the fixes in `ladybird-fixes.patch`, none of them built yet.

## Descriptors (the fd probe, page, bc741e51b-based probe build, 18:40 to 19:30)

A thread in `LibWebView::Application::create` counted fds 0 to 1023 every 10 s, sorted by fstat. At
rest it counts 132 to 139: 70 pipes, 14 sockets, 44 to 51 regular files, 4 other.
- Pipes and sockets stay flat over the whole crawl, plus 8 pipes and 2 sockets once a site starts a
  Worker.
- Regular files carry all the growth, from 51 at rest to 988 at git-scm.com in Chromium, where
  EMFILE ended Ladybird. They are the anon files behind AnonymousBuffers.
- They fall back only partly: after lite.cnn.com from 279 to 150, after choosealicense.com to 85.
  Heavy pages add hundreds (react.dev about 300). Firefox's run follows the same line, 51 to 723.
- So it is retention per page with a late release, rising until the 1024-entry table runs out.
- The Ladybird agent's combined build makes AnonymousBuffer plain memory with no file.

Crashes in those two runs:
- EMFILE, as before.
- Ctrl+T, fixed in `ea9fa0fee`.
- **A navigation that races a traversal** (Firefox, bun.sh, "the site again": Ctrl+L to the same
  site right after the clicks):
  - Message: "VERIFICATION FAILED: target_entry->step() == displayed_entry->step() at
    Libraries/LibWeb/HTML/TraversableNavigable.cpp:951".
  - Upstream relaxed that assertion after the pin, in 394312ab5a "Let newer navigations win history
    races" (2026-06-15), and its master has no replace assertion and no step order for push.
  - Fix, in `ladybird-fixes.patch`: the replace assertion and push's step-order assertion dropped,
    as upstream has them now. Its crawl case is that step.
- Firefox, www.typescriptlang.org: "too much recursion". To recheck once gap 10's fix is in.

## The agents page's videos and the thread limit (20:30 to 21:10, e998013ce package, Chromium)

slopshare.dev/v0.1.8/agents/ renders whole in Ladybird: 45 cards, each a `<video controls
preload="none" poster=...>`.

- One card's video played from the controls bar's play at 9 to 11 presented frames per 2 s, about
  4.5 fps, against about 10.5 for the same video alone on a page.
- About 18 s in, Ladybird ended: "VERIFICATION FAILED: rc == 0 at
  Libraries/LibThreading/Thread.cpp:125", which is `Thread::start` after `pthread_create`.
- Live Workers, counted from the page:
  - 42 at rest after the load (64 started by then);
  - 61 or 62 while the video played;
  - 50 to 66 as threads came and went;
  - then the failure.
- The failing start, named by the package's symbol map: `Media::DecodedVideoProducer::try_create`,
  from `Media::PlaybackManager::prepare_playback_from_demuxer`, from
  `PlaybackManager::add_media_source`'s task on `Threading::ThreadPool`. That is another video
  element's decoder being made while one plays.
- Thread names were not available: an override that would print each thread's entry printed
  nothing, so the thread Worker script is not served from page/process-worker.mjs.
- Cause: the pin does not honour `preload="none"`. Its fetch steps carry the spec's optional
  substeps as a FIXME, so every one of the 45 elements fetches its video and sets up a
  PlaybackManager. Each video that gets that far takes a "Video Decoder" thread and FFmpeg's
  `min(CPUs, 4)` threads, and LibThreading's pool takes 4 more the first time it is used.
  threads@0 allows 64.

In `ladybird-fixes.patch` (staged with the whole chain, its thread-local pass included; not built yet):
- HTMLMediaElement runs those substeps for `preload="none"`, unless the element has `autoplay` or
  is already playing: NETWORK_IDLE, `suspend`, and no more delaying the load event. `play_element()`
  then fetches and sets up the decoders. A load restarts clean.
- `Threading::Thread::try_start()`: a thread the system cannot create is an error. The reference the
  thread would have held is released, and the Thread is startable again. `start()` is
  `MUST(try_start())`.
- The video and audio producers start their decoder thread with it, so a decoder that cannot get a
  thread fails its own media element (DecoderError, the element's media error), not the browser.

Not changed: FFmpeg's thread count. Decoding is not the limit (203 fps on one thread), and with one
video playing at a time its threads are not what runs out. Also left as is: a played and then paused
video keeps its "Video Decoder" thread while suspended, though FFmpeg's context is cleared after
10 s. So after about 20 videos played one after another, a later one fails as an error rather than
ending Ladybird. The test once the Qt build has the patch: three cards played in turn, 20 s each, in
both browsers, with the threads counted.

## LibWasm (gaps 9 and 10 of `20261125-092706-dolly-in-ladybird`)

In `ladybird-fixes.patch`:
- **Gap 9**: a 32-bit memory's 8 GiB reservation only `#if WASM_COMPILED_FAULT_RECOVERY_SUPPORTED`
  (0 on Dolly).
- **Gap 10**: TAILCALL as musttail, and so direct threading, only where clang's WebAssembly has
  tail calls (option (b)).
- Before them, measured on the e998013ce image: `new WebAssembly.Memory({ initial: 1 })` ends
  Ladybird with "mmap: Out of memory (errno=48)" at AbstractMachine.cpp:155.

Option (a), LibWasm built with tail calls, measured in a default session in Chromium (19:31). The
program is a chain of 1,000,000 handlers, each musttail-calling the next through a table filled at
run time, so clang cannot turn it into a loop:

| build | result |
|---|---|
| `c++ -O2 -Xclang -target-feature -Xclang +tail-call` | return_call_indirect; runs, sum 500000500000. Dolly's loader and V8 take tail calls. |
| without the feature | musttail ignored (2 warnings); "Maximum call stack size exceeded" |
| the tail-call build through Ladybird's `wasm-opt --spill-pointers --fpcast-emu` | "Maximum call stack size exceeded", with `--enable-tail-call` too |
| a plain program through the same wasm-opt | runs |

So (a) holds up to the package's wasm-opt step and no further. The spill pass has to restore the
stack pointer after each call, and the cast emulation calls through thunks; either way a tail call
becomes a call. Option (b) is the one for the package. Its per-step numbers on bench.html come with
the next package that holds `ladybird-fixes.patch` (the Ladybird agent's Qt build).

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. Ladybird ships as it is in v0.1.10.
