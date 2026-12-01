# dolly-build's relay lets a build step read HTTP services of the build machine

- STATUS: CLOSED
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

## Also confirmed about the build (2 December, Chrome, 0.1.9)

- The relay answers any client on the machine while a build runs: another process asked
  `/relay/http/127.0.0.1:SINK/asked-by-another-process` on the build's port and got the sink's
  answer (`logs/dolly-build-leads.log`). No token. A page in the user's own browser was not tried.
- A step's escape sequences reach the user's terminal: `ESC ] 0 ; TITLE BEL` from a `SLOP` row
  was in dolly-build's stderr byte for byte (the same log; `scripts/dolly-build.mjs:386`).
- The build's Chrome runs with `--no-sandbox`: Playwright adds it unless `chromiumSandbox: true`
  is passed, and `dolly-build` does not pass it (`:63-64`; `logs/dolly-build-sandbox.log`).
  Finding F3 of 2026-11-07, still so.

Not run: Firefox (the relay is Node's, so the browser should not matter).

## Done when

- The relay refuses a target that resolves to a loopback, link-local, private or unspecified
  address, before connecting and again at every redirect hop (`redirect: "manual"`, at most 10
  hops), unless the user named that origin on the command line (`--reach ORIGIN`, repeatable).
  The refusal is a 403 whose text names the origin and the flag.
- The relay answers only requests that carry a token the build page was given (a random path
  segment), so no other page or process uses it.
- The log callback replaces control characters other than tab, newline and carriage return.
- The launch passes `chromiumSandbox: true`; `--no-browser-sandbox` turns it off where the
  browser cannot start so (the owner's decision D4 in the plan).
- A test in `test/npm-browser.mjs`, written first: a build step asks a 127.0.0.1 listener and a
  public-looking host that redirects to it; nothing arrives at the listener and the step fails
  with the refusal; with `--reach` the existing pip case passes.

## State, 2 December 2026

Confirmed and recorded; nothing implemented (the audit implements nothing). Step 2 of the plan.
The owner's decision that remains: whether a build is also bound by the recipe's `HTTP` rows
(PLAN.md, owner decisions).

## State, 2 December 2026: decided by the owner; B3 fixed

The owner, D2 and D4 (`tasks/20261201-211443-owner-decisions`): "I want the builds to be flexible
and convenient, the important part is when running the actual image." So a build step's requests
keep reaching what the building machine reaches (H2), the relay keeps answering local processes
(B1) and a step's output keeps reaching the terminal as it is (B2): no `--reach` flag. AGENTS.md
says the perimeter is the running image's, and `docs/npm.md` says a build reaches what the
machine reaches.

B3, the browser's OS sandbox (D4: on by default, a flag to turn it off): `scripts/dolly-build.mjs`
launches Chrome and Chromium with `chromiumSandbox` unless `--no-browser-sandbox` is given; where
the browser cannot start its sandbox, dolly-build says so and names the flag. Measured with
Playwright's launch on this machine: Chrome 156 starts with its sandbox; in a unit with user
namespaces forbidden (`RestrictNamespaces=yes`, `NoNewPrivileges=yes`) it fails with "The setuid
sandbox is not running as root" and "Failed to move to new namespace", the words dolly-build
matches. `test/npm-browser.mjs` passes in Chromium and Firefox with the sandbox on (it packages this
checkout and runs `dolly-build` in both). Not measured: the CI workflow `init` writes, on a hosted
runner (Playwright's Chromium headless shell); if that runner gives no sandbox, the error names
the flag for the workflow's build line.
