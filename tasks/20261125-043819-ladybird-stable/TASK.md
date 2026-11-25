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

## Crawl (`feature/ladybird-desktop`, `demos/ladybird/test/ladybird-crawl-browser.mjs`)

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
