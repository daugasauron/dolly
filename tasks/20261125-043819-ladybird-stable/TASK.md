# Ladybird reasonably stable on Qt: crashes fixed, tabs, the showcase videos, then Dolly inside Ladybird inside Dolly

- STATUS: OPEN
- PRIORITY: 250
- TAGS: ladybird,owner,0.1.9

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
  GSK's cairo and the display's present. Splitting those needs a profile with names (the package's
  symbol map, requested).
