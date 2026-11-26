# A pack download that breaks midway is fatal: the page stops at "FATAL network error" and never retries

- STATUS: CLOSED
- PRIORITY: 140
- TAGS: bug,page,0.1.9

Found while recording v0.1.8's demos page (2026-11-21, 14:16): one of five loads of
https://slopshare.dev/v0.1.8/blender-flyover/ in Chrome stopped at "FATAL network error" with 60 of
496 MiB of its snapshot loaded, and stayed there. The other four loads, and the release's
file-by-file verify of the whole version an hour before, fetched every byte. The recording agent
found no retry in the page's pack loading. Frame:
`work/videos-2026-11-21/voxel-flyover-live/take2-network-error.png`.

## Done when

A pack fetch that fails midway is fetched again (from where it stopped, as ranges allow, or
whole) a bounded number of times before the page reports it, and a browser test that breaks one
fetch of a pack midway boots the image in Chromium and Firefox.

## Closed (2026-11-25)

A pack's download that fails, before its body or midway, is asked for again, whole, at most three
times in all, the bytes already handed on skipped (`page/packaged-snapshot.mjs`, `downloadedPack`);
then the start fails with a message that names the pack. `test/pack-retry-browser.mjs`: the server
sends half of the first pack asked for and cuts the connection; the default image starts and runs a
command, the pack asked for twice; a pack cut every time ends the start after three downloads with
its name in the page's log. It fails without the change ("/default/ failed to boot") and passes with
it in Chromium and Firefox, as do `snapshot-stream-browser.mjs` (a truncated pack still fails) and
`pack-store-browser.mjs`. Whole, not by range: the checkout server answers no ranges, and a site's
multipart pack is a manifest and parts, not one body.
