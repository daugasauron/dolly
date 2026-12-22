# G: GPUI on whitney, and Pi GPUI

Design and use: demos/gpui/README.md, demos/pi-gpui/README.md. Findings and measurements here.

## Findings

- Pi's RPC mode does not pass a tool's label on: a row says the tool's name in words.
- `whitney_fill` replaces what is under it, its alpha included; `whitney_triangles` goes over.
- fontdb (cosmic-text), built with its fontconfig feature, reads the folders of fonts only from
  /etc/fonts/fonts.conf: an image without it had no font at all. The patch loads /usr/share/fonts then.
- The smol crates take `target_family = "wasm"` for a browser's one thread (no `parking`, no blocking
  calls): the staging excepts Dolly's target in five of them by one rule.
- gpui_http_client's reqwest is in no path a program here runs, and brings tokio, rustls and ring; left out.
- A tree slimmed of build/rustc-port and build/rust-sources stages rust-build again, though it is reused:
  dist/static/rust's three archives put back in build/rust-sources (their hashes are the recipes' pins).
- Native runs of the app with only HOME set wrote in the real ~/.config through XDG_CONFIG_HOME: unset XDG_*.

## Measured

Natively (whitney's CPU path, AVX, 1180x800), 22 December 2026, load 20 to 27:
- first frame 11 ms; a frame of streaming or scrolling 1.3 ms in the mean, 4 ms at most, over 1,000 frames.
- A rare frame of 130 to 520 ms: a stack taken in one was in the write of the window's pixels, a file on the
  busy disk in this stand-in; not the app.
- The app's own crate at opt-level 3 and at upstream's 1: no difference over three runs each, interleaved.
- An idle window draws nothing (0 frames in 5 s).

In Dolly, 1180x800 under cher, d8615720e, load 9 to 21:
- Build: the package 237 to 376 s over its crates' stage, peak 4.9 GB, 26.6 MB; the crates' stage 1,115 s.
- test/pi-gpui-browser.mjs, CPU path: 10 of 10 in Chrome (median frame 11.4 to 15.6 ms a run) and in
  Firefox (11.9 to 17.9). GPU path, one run each: Chrome 8.5 ms, Firefox 8.9.
- A traced scroll frame in Chrome, 16 ms: 9 in GPUI's layout and paint, 3 in compositing, 3 in the write to cher.
- The worst frame of a run was 150 to 510 ms. Traced once, 257 ms: 208 of them compiled shaping plans, one a word
  (cosmic-text 0.14.2); gpui-0.2.2/cosmic-text.patch keeps them. Five runs of each image, alternating, Chrome,
  CPU path, load 7 to 16, the worst frame of each run in ms, d8615720e's image (09637295) then the patch's (67730612):
  - 100 turns scrolled: 113 78 106 103 88, then 66 72 60 87 55.
  - 100 turns opened and laid out at another width: 155 168 171 215 166, then 103 136 143 178 103.
  - the test's flow, with a long answer: 340 285 264 197 194, then 316 358 79 53 37.
  Its 100 pictures of one conversation (Latin, Japanese, Arabic, Hebrew, Greek, Cyrillic, emoji, bold, code,
  tables) are the same pixel for pixel; natively a cache that confuses fonts changed 2,500 pixels or more of each.
- The test on 67730612, 10 of 10 in each, load 2 to 13; median frame and worst frame of a run in ms:
  CPU path, Chrome 9.7 to 13.5 and 43 to 79, Firefox 9.7 to 14.8 and 28 to 48; GPU path, Chrome 5.7 to 7.8 and
  71 to 104 (95% under 22 to 39), Firefox 4.8 to 7.4 and 25 to 50 (95% under 6 to 12).
- With the patch one frame of 282 ms was traced: 278 waited for the kernel, whose thread was in
  dolly_http_dispatch while the page's thread copied pixels for the test. The 316 and 358 above were not traced.
- `pi --version` had 10 s, which a first start in Firefox passed on the loaded machine: the version is
  read from Pi's package now, and a start that is slow is said to be starting.

## For the coordinator to add

- amy-categories: `pi-gpui` beside `pi`; config/*-images.txt: `pi-gpui`; the landing's tile: `pi-gpui`.
- demos/README.md's two lines (gpui, pi-gpui).

## Installed and launched, 22 December

- In a session of cher without it, on 67730612, CPU path, one run in Chrome and one in Firefox: `amy install
  pi-gpui`, opened from enya as `gpui`, one scripted turn with its tool, closed with no process left, opened again
  with a second turn, closed. Ready 4.2 to 4.4 s after Enter. No test of its own: padu-launch-browser.mjs has the path.
- enya ran `pi gpui`, the application's name, as the command `pi` with an argument (a line with a space is one).
  The coordinator changes enya in round/22.

## Chrome's slower frames on the GPU path

One traced run in Chrome on :155 (242 frames, median 10.6 ms, 95% under 27.6; traced runs are slower).

- 46 frames of 18 ms and more, mean 36 ms, of which 25.6 ms is `mojo_gpu_surface_handle` in `whitney_present`: it
  sends the frame's batch and waits for the answer. Pi GPUI's layout and paint are 8.6 ms of them. In the other
  196 frames, mean 8.4 ms, the same wait is 1.4 ms.
- 57 such waits are over 12 ms, 1,134 ms in all, most of them 17 to 22 ms. The GPU Worker is idle in 1,068 ms of that.
  cher is then blocked in one call of its own for 1,071 ms, which ends within 2 ms of the application's wait in 48.
- Read from `host/gpu/worker.mjs`, not traced: the Worker answers the batches of all processes in one order
  (`serial`), and a batch of a scope with three presented frames not yet retired waits there (`queueFull`), with
  whatever is behind it. So a frame of the application would wait for cher's to retire. cher's module has no
  names, so that its call is a GPU batch is inferred.
- Not known: whether cher's frames retire late for the GPU's work or for the page's next frame, and why
  Firefox (95% under 6 to 12 ms) does not show it; Firefox was not traced.
