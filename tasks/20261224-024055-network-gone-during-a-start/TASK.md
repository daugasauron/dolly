# When the network goes during a start, the page gives up at once or gives a wrong reason

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,page,network,ux,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
Nothing saved is lost, and packs already read are kept, so a reload goes on from there. But the page does not say so, and in four places it says something else.

1. **"Run npm run image" to a visitor.** An image's metadata that does not arrive, for whatever reason, becomes "The packaged NAME snapshot is missing. Run npm run image -- NAME first." (`page/packaged-snapshot.mjs:44-50`: `catch` without the error). Someone on a train reads that the site is broken.
2. **A build starts to build what it could not read.** The same failure inside a build is caught without a look (`site/image-build.mjs:55-71`): "building missing NAME artifact", and the page begins to build a published image from source. After a short break in the network that is a very long build in place of one download.
3. **Three tries within a moment.** A pack is asked for three times, one straight after the other (`page/packaged-snapshot.mjs:176-216`). That mends a connection cut once (task 20261121-063157-pack-retry), not a phone that changes from Wi-Fi to mobile: with no network each try fails at once. The kernel, the metadata and the catalog are asked for once (`page/worker-image.mjs:45`).
   Then: "FATAL pack 64 letters failed in 3 downloads: Failed to fetch". `fatal()` offers no link (`page/browser.mjs:144-152`); an ended image has "Reload to start again" (`:169`).
4. **`boot()` never answers.** Where the runtime Worker's own file does not load, its error comes while the page still loads the host modules. `rejectReady` is null then, so `fatal()` writes the text and ends the Worker (`:203-207`); `boot()` goes on, and waits at `:258-271` for a Worker that is gone. An embedding's `await boot()` neither returns nor throws. The text is on the page; the page's own code never learns of it.

Two smaller ones of the same kind:
- `amy install` without a network says "Input/output error": every failure but a refusal by the policy becomes EIO (`host/packages/transport.mjs`, last `catch`), and `amy.c:101` prints the errno's words.
- Every try asks with `cache: "force-cache"` (`page/packaged-snapshot.mjs:179`, `page/static-asset.mjs:141`). If the browser's cache ever holds a wrong body for a pack, all tries and all reloads get the same one. The address names the content, so this needs a server or a proxy that once answered wrongly; not seen.

**A guess, to be measured:** a download that stops without breaking has no limit in the page. "loading userspace: 60 / 496 MiB" then stands until the browser gives up. `http@0` and `packages@0` for another directory both have a limit on waiting for the next bytes.

## Ways to reconcile
1. **Recommended:** the page side only, no image rebuilt. Keep the reason in 1; build in 2 only on an HTTP 404 or on inputs that differ; wait between tries (say 1, 4 and 15 seconds, saying "waiting for the network"), the later ones with `cache: "reload"`; remember a Worker's early error and reject with it; let `fatal()` show the reload link. A JSON import hides the HTTP status, so 1 and 2 need `fetch` there, or both reasons in one sentence.
2. Only the words and the link. Small, but 2 and 4 stay.

## Done when
A browser test that cuts the network (a) before the metadata, (b) amid a pack for five seconds, (c) for the Worker's file: (a) names the network, (b) starts by itself, (c) rejects `boot()`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
