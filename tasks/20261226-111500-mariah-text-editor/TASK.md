# mariah: a text editor on cher

- STATUS: OPEN
- PRIORITY: 200
- TAGS: demos,mariah,0.1.12

The owner, 25 December: "one modern text editor with nice look and feel that suits the environment with like syntax highlighting,
buttons etc.", in the workspace.

## State, 26 December 2026

Branch `swarm/mariah-unlock`: the program, its page `editor`, its place in cher's list, the workspace (`EDITOR=mariah`) and npm's list.
Built and played on the base of 0.1.11, not yet with this round's Rust.

Left for the next version:

- `demos/mariah/config/gpui-whitney.patch` (a finger taps, scrolls with a flick and selects) belongs in `demos/gpui/gpui-whitney`:
  there it serves Pi GPUI and Padu too, and rebuilds both. It is a patch of mariah's own so that this release builds neither again.
  Pi GPUI's and Padu's browser tests have to pass with it before the patch goes.
- One cursor, no folding, UTF-8 only, no colours above 4 MiB.

## Found on the way

- Save in the bar did nothing, and no click arrived: the page ran under `phone-shell`, which passes no mouse on
  (20261226-111600-phone-shell-mouse). The page runs under `cher`, as the workspace does.
- The page's files were empty: what a `SLOP` step writes is kept only where the recipe declares it, and `FOLDER /workspace` was missing.
  `demos/mariah/test/mariah-browser.mjs` now asserts both.
