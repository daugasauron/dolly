# Going back to a Dolly page can show its last picture with nothing alive behind it

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,page,mobile,ux,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
Browsers keep a page whole when one leaves it, and show it again on Back (the back/forward cache). Dolly ends everything when the page is left: `addEventListener("pagehide", () => { host?.dispose(); runtimeWorker?.terminate(); })` (`page/browser.mjs:187`). Nothing listens for `pageshow`: `git grep pageshow` finds no line, on main or on the round.

If the browser did keep the page, the person sees the shell or the program just as it was. No key does anything, and nothing says why; `data-dolly-status` still says "ready", and a page of one's own holds a handle that seems to work. A reload helps, for those who think of it.

The work of the tab is gone, as when leaving any other way. That loss is not new; that the page looks alive is.

**Read:** the one listener, and that it does not ask `event.persisted`. **Not known:** which browsers keep such a page. Safari on the iPhone keeps most, and going back there is a swipe from the edge. Chrome has a long list of reasons against, and none was looked up for a page with isolation headers whose Workers have ended.

## Ways to reconcile
1. **Recommended:** `pageshow` with `event.persisted` reloads the page. A saved session's address then opens the save again. One line, page only, no image rebuilt. Where the browser never keeps the page, it never runs.
2. Do not end the runtime when `event.persisted` is true, so that Back finds the work still there. That is what a person wants, but a page with running Workers is often not kept, and one that is may be dropped later without a word. Worth a trial after 1.

## Done when
In Chrome, Firefox and WebKit: open `/default/`, follow a link, go back. The page is new, or the program answers. The test says for each browser whether `persisted` was true.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
