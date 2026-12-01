# A custom tab loaded at /custom/rebuild/ drops the HTTP policy it inherited

- STATUS: CLOSED
- PRIORITY: 270
- TAGS: security,boundary,audit

Hole H3 of the arch-03 audit (`tasks/20261201-093700-arch-03`, plan in
`work/arch03-evidence/PLAN.md`). Tier 1, its own authority: the HTTP policy.

## What the code does

A tab opened with "Open image" holds, in its `sessionStorage`, the recipe and what it inherited
from the page that built it: that page's HTTP policies (`site/custom-image.mjs:35-36`). At
`/custom/run/` the tab's network is the intersection of them (`page/network.mjs:17-18`). At
`/custom/rebuild/` the same tab passes none: `site/site.mjs:91` reads
`inherited: rebuild ? undefined : custom`. The tab then has the site's own policy, which admits
every URL, and the recipe's own `HTTP` rows, which the recipe's author chose.

The guest cannot navigate the tab. The user can, and the site leads there: `/custom/` in that
tab shows the tab's recipe (`site/custom-dollyfile.mjs:14`) and its Build button goes to
`/custom/rebuild/` (`:46`); the error for a missing cached image says "Rebuild the exact image"
(`site/custom-image.mjs:12`).

## Evidence (2 December 2026, Chromium and Firefox, this tree)

`work/arch03-evidence/probes/rebuild-inherited-policy.mjs`, logs
`logs/rebuild-inherited-policy.*.log`. A tab whose `dolly-custom-inherited` is
`{"policies":[{"rules":[]}]}` (a policy that admits nothing), loaded at `/custom/rebuild/` with a
recipe that has curl: `curl http://127.0.0.1:SINK/with-inherited-policy` exited 0 and the GET
arrived at the listener. Control: the same recipe under the page's own `{ rules: [] }`: curl
exited 9 and nothing arrived.

Not run: the whole path from a building page through "Open image" and the `/custom/` editor.

## Done when

- A rebuild in a tab that holds inherited policies builds and runs under them: `site/site.mjs`
  passes the tab's `policies` for a rebuild too (and none where the tab holds none, as a recipe
  typed into `/custom/` in a fresh tab does).
- A test first, in `test/image-network-browser.mjs`: the probe's two cases, with nothing arriving
  in either, both browsers.

## Closed, 2 December 2026

`7c3e2109a` (branch `fix/arch-03`): `site/site.mjs` passes the tab's inherited policies for a
rebuild too, and none where the tab holds none. `test/image-network-browser.mjs` rebuilds the
test's recipe (rows `HTTP GET ORIGIN/fixture/http.txt`, `HTTP GET ORIGIN/wide/*`) in a tab that
inherited `{ rules: [{ origin, pathPrefix: "/fixture/" }] }`, on the site's own policy (any URL):
`/fixture/http.txt` answers, `/wide/x` is refused and never reaches the server. Before the fix
curl exited 22 there (the request arrived and got 404): `logs/implement-2b-image-network-before.chromium.log`.
The control, the page's own policy refusing a declared request, is the test's first page. After:
`image-network-browser.mjs` and `session-without-http-browser.mjs` pass in Chromium and Firefox,
the source suite 477/477 (`logs/implement-2b-*.log`, under `work/arch03-evidence/`). The fresh-tab
case is the test's first page, a rebuild with no inherited policy, which still opens.
