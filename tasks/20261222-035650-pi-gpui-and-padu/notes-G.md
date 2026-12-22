# G: GPUI on whitney, and Pi GPUI

Design and use: demos/gpui/README.md, demos/pi-gpui/README.md. Findings and measurements here.

## Findings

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
- One earlier frame of 538 took 498 ms. It did not come back in those 1,000, and its cause is not known.
- An idle window draws nothing (0 frames in 5 s).

## For the coordinator to add

- amy-categories: `pi-gpui` beside `pi`; config/*-images.txt: `pi-gpui`; the landing's tile: `pi-gpui`.
- demos/README.md's two lines (gpui, pi-gpui).
