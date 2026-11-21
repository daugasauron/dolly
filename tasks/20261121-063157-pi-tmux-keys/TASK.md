# Pi warns under the tmux of npm's template: extended-keys-format is xterm, it wants csi-u

- STATUS: OPEN
- PRIORITY: 80
- TAGS: bug,npm,pi,0.1.9

Found in v0.1.8's npm-pi-agent video (2026-11-21): in the project `dolly-build init` writes,
Pi starts under tmux and warns "tmux extended-keys-format is xterm. Pi works best with csi-u. Add
`set -g extended-keys-format csi-u` to ~/.tmux.conf and restart tmux." The warning is visible in
the published video.

## Done when

Pi in the template's tmux starts without the warning, by the template's tmux configuration or
Pi's, with the reason in the commit, checked in Chromium and Firefox.
