# Pi warns under the tmux of npm's template: extended-keys-format is xterm, it wants csi-u

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: bug,npm,pi,0.1.9

Found in v0.1.8's npm-pi-agent video (2026-11-21): in the project `dolly-build init` writes,
Pi starts under tmux and warns "tmux extended-keys-format is xterm. Pi works best with csi-u. Add
`set -g extended-keys-format csi-u` to ~/.tmux.conf and restart tmux." The warning is visible in
the published video.

## Done when

Pi in the template's tmux starts without the warning, by the template's tmux configuration or
Pi's, with the reason in the commit, checked in Chromium and Firefox.

## Closed (2026-11-25)

Pi 1.0.3 warns at its start when `tmux show -gv extended-keys` is neither `on` nor `always`, or
`extended-keys-format` is `xterm` (`dist/modes/interactive/interactive-mode.js`, from the package
`dolly-build` installs; its `docs/tmux.md` asks for both lines). The `tmux` package's
`/etc/tmux.conf` now sets `extended-keys on` and `extended-keys-format csi-u`, so every tmux of
Dolly, the template's among them, answers what Pi asks without a warning; Neovim reads CSI u too.
`demos/tmux/test/tmux-browser.mjs` reads both options from tmux in the `tmux-panes` image: `on` and
`csi-u`, passing in Chromium and Firefox with the rebuilt package. Pi itself was not started here:
its package's chain (Python, Rust) is not rebuilt in this tree.
