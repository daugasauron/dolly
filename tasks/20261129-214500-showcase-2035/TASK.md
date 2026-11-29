# "A transmission from 2035" goes into 0.1.9's showcase

- STATUS: OPEN
- PRIORITY: 140
- TAGS: 0.1.9,showcase,video

The owner, 29 November: the "a transmission from 2035" video goes with the release.

work/videos-2026-11-29/pi-desktop-live/pi-2035.mp4 (2:45, poster pi-2035.jpg, README there): Pi on
the desktop writes a C/SDL2 demo ("DOLLY / TRANSMISSION 001", a scroller in the voice of The Birth
& Death of JavaScript), compiles it with cc in the tab, and asks a second Pi on Qwen3.5-2B (gpu@0)
for a haiku. Recorded on the 0.1.9 candidate on 9045; openai/gpt-6.1-sol, $0.42.

## Done when

After v0.1.9 is published (docs/deployment.md, "The showcase follows"): the video (re-encoded near
the showcase's sizes, 26 MB now) and its poster are in sites/slopshare.dev/agents/ with an entry in
its index.html, deployed by `release-checklist.sh --showcase`. If the showcase must be recorded on
the published version, record it again there with record.mjs (SITE=https://slopshare.dev/).
