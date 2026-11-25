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
