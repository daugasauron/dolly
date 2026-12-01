# dolly-build's relay lets a build step read HTTP services of the build machine

- STATUS: OPEN
- PRIORITY: 290
- TAGS: security,boundary,audit

Hole H2 of the arch-03 audit (`tasks/20261201-093700-arch-03`, plan in
`work/arch03-evidence/PLAN.md`). Tier 1: data outside the session, on the machine that runs
`dolly-build`.

## What the code does

`dolly-build` builds the image in a headless browser whose page has no HTTP policy
(`scripts/dolly-build.mjs:388-390`: `buildImageInPage(..., relay)` without a policy;
`scripts/page-image-build.mjs:35`). Every request a build step makes through `http@0` is fetched
by Node, not by the browser: the page asks `/relay/SCHEME/HOST/PATH` of dolly-build's own server
(`scripts/dolly-build.mjs:305-333`), which calls Node's `fetch` with the step's method, headers
and body and `redirect: "follow"`. Node's fetch has no same-origin rule, no CORS and no
private-network check, so a step reads what a browser page could not:

- any HTTP service on `127.0.0.1` or the local network of the build machine, the whole answer;
- wherever a remote server redirects it, an address of the build machine included;
- in CI, by the same path, a link-local metadata service (not probed: probes stayed on 127.0.0.1).

The recipe is the user's, but its steps run code the user did not write (`pip install`,
`npm install`, a compiler's build scripts). A recipe without an `HTTP` row still builds with
this reach: the rows bind the site's page, not the build.

## Evidence (2 December 2026, released 0.1.9 from the local registry, Chrome)

`work/arch03-evidence/probes/dolly-build-relay.mjs`, log `logs/dolly-build-relay.chrome.log`.
Two 127.0.0.1 listeners, neither sending a CORS header. One `SLOP` row with curl:

- `GET /secret` arrived at A (no `Origin` header: Node sent it); the step read
  `TOKEN-on-the-build-machine` and sent it back as `GET /echo/TOKEN-on-the-build-machine`;
- `GET /hop` at A answered 302 to B on another port; `GET /secret2` arrived at B and the step
  sent what it read back as `GET /echo2/SECOND-after-a-redirect`.

dolly-build printed `the build reaches http://127.0.0.1:PORT` once, and at the end "its page lets
the image make no request: the recipe declares no HTTP row".

`test/npm-browser.mjs:319-344` relies on the same reach: its build installs from a pip index on
127.0.0.1 that sends no CORS header.

## Not confirmed (leads)

- Firefox was not run; the relay is Node's, so the browser should not matter.
- Any other local process, or a page in the user's own browser, can ask the relay while a build
  runs (a random port on 127.0.0.1, no token). Read only: not probed.
- `dollyBuildLog` writes the build's output to the user's terminal unfiltered
  (`scripts/dolly-build.mjs:386`): escape sequences of a step reach it. Read only.
- Playwright starts Chromium without its OS sandbox unless `chromiumSandbox: true` is passed;
  `dolly-build` does not pass it (`:63-64`). Read only (finding F3 of 2026-11-07).

## Done when

- The relay refuses a target that resolves to a loopback, link-local, private or unspecified
  address, before connecting and again at every redirect hop (`redirect: "manual"`, at most 10
  hops), unless the user named that origin on the command line (`--reach ORIGIN`, repeatable).
  The refusal is a 403 whose text names the origin and the flag.
- The relay answers only requests that carry a token the build page was given (a random path
  segment), so no other page or process uses it.
- A test in `test/npm-browser.mjs`, written first: a build step asks a 127.0.0.1 listener and a
  public-looking host that redirects to it; nothing arrives at the listener and the step fails
  with the refusal; with `--reach` the existing pip case passes.

## State, 2 December 2026

Confirmed and recorded; nothing implemented (the audit implements nothing). Step 2 of the plan.
The owner's decision that remains: whether a build is also bound by the recipe's `HTTP` rows
(PLAN.md, owner decisions).
