# Where the browser refuses the site storage, or one file does not arrive, the page stays empty

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: audit,page,ux,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
`terminal.html:14` begins with an empty `<pre>`. All words come from `site/route.mjs` or from what it loads. In three cases it never gets that far, and the visitor sees an empty page: no message, no end.

1. **Storage blocked** (Chrome's "block all cookies", a company's policy). There `sessionStorage` itself throws a SecurityError. `site/route.mjs:20` reads it before anything else, outside every `try`. Nothing of the image needs it: packs have a way without a store (`page/pack-store.mjs`, `noStore`), and saving has its own message. So one tidying line stops an image that could run.
2. **The service worker is refused or does not load**, on a server that sends no isolation headers (GitHub Pages). `register()` at `:39` rejects, outside every `try`. The two cases below it, one of them "service workers are unavailable", do have a message.
3. **`route.mjs` itself does not arrive.** A module script that fails says nothing on the page.

`site/sessions.mjs:16` is alike: the catalog is loaded before the `try` at the file's end, so the list of saves stays at its first words when that one file fails.

That `sessionStorage` throws is the HTML standard's rule; which settings of today's browsers do it was not tried here.

## Ways to reconcile
1. **Recommended:** put a sentence into `terminal.html`'s `<pre>`, which the start replaces ("Dolly is loading. If this stays, reload; it needs JavaScript and site storage."). It covers all three, and pages without JavaScript. And move the `sessionStorage` line and `register()` into one `try` that ends in `failed()`. Routes are generated again; no image is rebuilt.
2. Only the `try`. Case 3 stays.

## Done when
With `sessionStorage` made to throw, `/default/` starts. With `coi-serviceworker.js` answering 404 on a server without the headers, and with `route.mjs` answering 404, the page has words.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
