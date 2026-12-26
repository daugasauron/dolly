# Small faults on the page side: indicators that never hide again, and lines that do nothing

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,page,host-modules,cleanup,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
1. **Indicators stay for ever.** An offered download holds the page's indicators shown (`host/download/download.mjs:50`), and only removing the
   offer lets go (`:55`). `dispose` (`:98`) removes the panel and does not let go, and the page keeps the holder
   (`page/page-indicators.mjs`). So: offer a download, then `nena disable download` before pressing Save. The indicators no longer hide after ten
   seconds. `host/href/href.mjs:85` does it right. One line: `indicators.hold("download", false)` in `dispose`.
2. **A dead line.** `host/gpu/gpu.mjs:144` lets go of a hold named "gpu" that nothing takes, and `git log -S` finds no taker.
3. **A bell nobody hears.** `publish_lease` in `host/touch/kernel.c` notifies the lease's word; `host/touch/touch.mjs:199-200` reads it at the
   service tick only. Either wait on it or drop the notification (the second costs up to 16 ms, as now). Motion copied it.
4. **A refused copy is told in one place only.** Ctrl+Shift+C in the display leaves a `dataset` value when the browser refuses
   (`host/display/display.mjs`); the clipboard module shows a message for the same refusal.
5. **The page's colours, five times**: `page/browser.mjs:23-27`, `host/display/display.mjs:31-34`, `host/html/html.mjs:14-16`,
   `host/microphone/microphone.mjs:35-36`, `site/route.css:15-22`.

## Ways to reconcile
1. Recommended: 1, 2, 4 and the microphone's colours now (page only, nothing rebuilt); 3 with the next change of touch's kernel side.
2. For 5, leave the defaults that stand for a page without the site's style.

## Done when
After `nena disable download` with an offer open, `data-indicators` is `hidden` within eleven seconds; `git grep 'hold("gpu"' host` is empty.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
