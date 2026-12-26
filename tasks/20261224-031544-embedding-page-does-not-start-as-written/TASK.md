# The embedding guide's page does not start on an ordinary server, and the message does not say what to do

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,npm,docs,page,parked

## State

Found by following docs/embedding.md to the letter in an empty folder, 24 December 2026, at main 069e5a4c0, 0.1.11 packages, Chrome without a window. Nothing is changed. Still so on round/0.1.12 (edf841846): its docs/embedding.md, "Serving", lists the same headers and nothing more; only docs/company.md, step 8, says that https is needed.

## The finding

Install (one command) and page (one file) are right. Then the guide says which headers to send, but gives no server that sends them.

| Served by | What appears |
| --- | --- |
| `python3 -m http.server`, the server docs/npm.md uses | `FATAL Required host module runtime@0 is unavailable: cross-origin isolation is required` |
| a server with both headers | a terminal, 1.3 s after opening |
| the same server, opened by a colleague at `http://` and a name | the same FATAL, though the headers are there |

- The message (host/runtime/runtime.mjs:10) names neither the two headers nor https. "Required host module ... is unavailable" sends one to look for a missing package.
- Browsers ignore the headers on plain `http://` anywhere but on localhost. No document on main says so, and here following "Serving" to the letter does not help.
- The remedy is already on the reader's disk: `coi-serviceworker.js` is in `@daugasauron/dolly`, and the pages `dolly-build` writes use it. docs/embedding.md does not mention it.

## Ways to reconcile

1. (Recommended) Two things. The message tells the two cases apart by `isSecureContext`: "this page needs https:// (or localhost)", or "the server must send Cross-Origin-Opener-Policy: same-origin and Cross-Origin-Embedder-Policy: require-corp". And the guide's "Serving" begins with a server to copy, or the page's line for `coi-serviceworker.js`, and says https. The page side of `runtime@0` and one document; no image is rebuilt.
2. The document alone. Leaves the message, which is what people paste into a search.

## Done when

The guide's commands and page, copied into an empty folder and served as it says, end in a terminal; and over plain http at another name the page says that it needs https.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
