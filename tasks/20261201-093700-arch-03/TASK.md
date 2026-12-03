# AGENTS.md's perimeter wording against the modules that hold no import: mailboxes, and packages@0's fetch

- STATUS: OPEN
- PRIORITY: 250
- TAGS: audit,boundary,architecture

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules).

## What it is

AGENTS.md: "The outer imports of the main runtime and their trusted browser implementations are
the security perimeter" and "`env.dolly_http_dispatch` is the sole intentional agent-selected
network edge." `abi/dolly-browser-0.wat` calls itself the complete outer import contract: 14
imports (13 functions and the memory), unchanged in name and signature since v0.1.5
(`work/audit-1201-evidence/arch/imports-per-tag.txt`), each with one owner, one kernel caller and
one page binding, all 14 named in `docs/browser-boundary.md`, checked by
`test/dolly.artifacts.mjs` and `test/browser-apis.test.mjs`. That part holds.

What the two sentences do not cover:

- Only 8 of the 22 modules own an import (runtime 7; http, download, html, gpu, audio,
  microphone, nena 1 each). Clipboard, upload, display, input, touch, snapshot, packages,
  threads and console reach browser APIs (clipboard, file picker, storage, Workers, fetch) through
  kernel exports the page calls and mailboxes in kernel memory, typed in each module's own WAT:
  23 `*_mailbox_address`-style exports. They are part of the perimeter and are not imports.
- `packages@0` fetches a directory the guest names, under the page's network policy
  (`page/network.mjs`), without crossing `dolly_http_dispatch` (closed task core-06, commit
  `fdfea7188`; `tasks/20261104-143110-modules-r5` moved amy's service off the broker on purpose).
  It is restricted to the site's package paths, yet it is a second way that guest-chosen input
  becomes a browser `fetch`.

`docs/browser-boundary.md` describes both accurately. AGENTS.md's wording is narrower than the
code.

## The question

Is the perimeter "the imports" or "the imports and the module mailboxes the page serves", and is
`packages@0`'s fetch an accepted second edge (same-site, immutable distribution bytes) or should
it be stated as an exception to "sole"? This is wording in AGENTS.md unless the owner wants the
fetch back behind `http@0`.

## What would settle it

A sentence each in AGENTS.md's Hard constraints, and for the mailbox surface the same exactness
the imports have: a test that the set of page-called kernel exports per module equals what the
module WATs declare (check whether `test/dolly.artifacts.mjs:420-444` already covers exports; the
audit confirmed it for imports only).

## State, 1 December 2026: what crosses, counted; a finding in packages@0

The owner wants this understood and strict. Counted in the tree: the trusted JavaScript of the
runtime Worker takes guest-controlled values in three ways, all of which are the perimeter:

- 13 import functions the kernel calls (`abi/dolly-browser-0.wat`; exact list,
  `test/dolly.artifacts.mjs:420`);
- 79 kernel exports it calls (`grep -rhoE 'kernel\.dolly_[a-z0-9_]+' host page site`); their
  results are the guest's. The kernel exports exactly what the contracts name
  (`test/dolly.artifacts.mjs:158`);
- 23 of those exports give the address of a mailbox, a fixed region of kernel memory whose words
  the module's WAT lays out; the Worker reads it at the service tick and posts what it found to
  the page, which holds no view of kernel memory.

Found by reading (not run in a browser): `packages@0` fetches a directory the guest names
(`host/packages/transport.mjs:83,107`). The page's own directory is fetched as the site's files;
another directory's files are admitted file by file by the page's HTTP policy
(`page/network.mjs:27-34`), whether or not the image has `http@0`: the manifest depends on
`runtime@0` only. An image with `packages@0` and without `http@0` can therefore send GET requests
with a path of its choosing wherever the policy admits, and an unconfigured policy admits any URL
(`page/http-policy.mjs:170,188`). 8 recipes declare `packages@0`.

## State, 1 December 2026: the owner

"arch-03: this is extremely important. I want a full fable audit/plan on how to solve this and
then an implementation in opus. This should be done *correctly* no shortcuts. I understand the
clipboard etc are "edges" but they are still "modular" and it's not close to as unsecure as it is
to be able to send HTTP requests or execute arbitrary Javascript, read files from the host etc.
etc. This is important."

A Fable agent audits and plans (brief `work/briefs-2026-12-01/arch-03.md`, branch
`audit/arch-03` in `work/night-1201`, plan to `work/arch03-evidence/PLAN.md`); an Opus agent
implements the plan after.

Paused later that evening: the owner set arch-06 as the focus with one agent at a time, so the audit was stopped before it wrote anything. Resume from the same brief when arch-06 allows.

## State, 2 December 2026: audited in part; the plan is written; steps 2b, 4, 5 and 5a done, 0 begun; the catalog-name lead settled

The audit and plan the owner asked for: `work/arch03-evidence/PLAN.md` (outside git; probes in
`probes/`, their output in `logs/`). One session of 2 December, no subagents, nothing implemented.
The plan's section 6 lists what was not looked at: the audit is not complete.

The answer, per configuration, for Tier 1 (a request, code in the page, data outside the session,
its own authority):

- The site: does not hold in one confirmed way. `packages@0` without `http@0` sends GETs to a
  directory the guest names and reads the answer where the server sends CORS
  (`tasks/20261201-143005-packages-network`, Chromium and Firefox).
- An npm embedding: the same, for the page `docs/embedding.md` shows (no `http` option),
  confirmed with the released 0.1.9. Closed where the page has any HTTP policy, which every site
  `dolly-build` writes has.
- `dolly-build`: does not hold. A build step's requests are Node's, so a step reads HTTP services
  of the build machine, redirects followed (`tasks/20261201-200819-arch-03-01`, Chrome, 0.1.9).

Found closed in what was read: no `eval`, `Function`, `importScripts`, XHR, WebSocket or beacon in
the trusted JavaScript; every `import()` and Worker URL is the page's own; every DOM sink that
parses markup takes a constant template; guest text is written as text; `html@0` copies an
allowlist into a scriptless sandboxed frame; a
build's `SOURCE` URL is judged by the same policy and needs `build@0`, which needs `http@0`;
`dolly-build` names its own output files. The counts of this task hold: 13 import functions and
the memory, 79 kernel exports called, 23 of them mailbox addresses.

The wording question of this task is answered in the plan's section 2: the perimeter is the
imports, the kernel exports the Workers call, the mailboxes, the Workers' messages to the page
and the Node tool; "sole edge" becomes "a request exists only with `http@0` enabled and only as
the policy admits, by three named callers". Proposed text for `AGENTS.md` and
`docs/browser-boundary.md` is there.

Whether every recipe location the parser accepts resolves under the image directory (the
plan's lead L7) is answered below under step 5a: by source, not always; now closed. Also
confirmed after the first commit: H1 on main's `boot()` without
`nena@0`, refused by the browser under the strict CSP of `docs/embedding.md`; three more findings
about `dolly-build` (task `20261201-200819-arch-03-01`); seven existing boundary tests pass in
both browsers.

Second pass of the same night, by reading (the integrator's order): every message the Workers
post to the page and every call site of a kernel export that returns an address or a size; the
module registry; the lease bridge; `http@0`'s mailbox; sessions, their import and the image cache
and pack store; `dso`'s import resolution and FFI; the Tier 2 gates of input, display, audio and
fullscreen. No further way to a request, a code or markup sink or another session's storage was
found. One more hole was confirmed in both browsers: a custom tab loaded at `/custom/rebuild/`
drops the HTTP policy it inherited (`tasks/20261201-202420-arch-03-02`, the plan's H3 and
step 2b).

Implemented on `fix/arch-03` the same morning: step 2b (H3 closed, its task closed with the
evidence; after it `custom-session-browser.mjs`, the `/custom/` editor's rebuild and "Open
image", also passes in both browsers) and step 4. Step 4's test, in `test/dolly.artifacts.mjs`, holds each module's
JavaScript (the runtime's being also `page/` and `site/`) to exactly the kernel functions its
contracts declare; three mutations (an undeclared name, a declared one no longer called, another
module's) each fail it. It found no dead export: the 17 modules' contracts declare 83 functions
and each is called by its own module. The 79 above was a grep of `kernel.dolly_`; the test also
counts `kernel?.dolly_session_service`, `_initialize`, `malloc` and `free`. 22 of the 83 return an
address (names ending `_address`).

Step 5 (commit `4e36c9f18`): `test/browser-apis.test.mjs` has a second table, per module
directory, `page` and `site`, of how often the trusted JavaScript writes each DOM and code sink
(`innerHTML`, `outerHTML`, `insertAdjacentHTML`, `srcdoc`, `document.write`,
`createContextualFragment`, `setHTMLUnsafe`, `DOMParser`, `.href =`, `.src =`, `setAttribute(`,
`window.open`, `location.`, `import(`, `createObjectURL`, `replaceSync`, `cssText`); a count that
differs fails. Every sink that parses markup into the live page must take a literal, or a const
of the same file that is one, interpolating only `DOLLY_UPLOAD_MAX_SIZE / 1073741824`; the four
today (`build`'s and `upload`'s `innerHTML`, `snapshot`'s `insertAdjacentHTML`, `html`'s `srcdoc`)
do. `html@0`'s one `DOMParser` (guest markup into a document without a browsing context, then an
allowlist copied) is counted, not held to a literal. The API table gains `eval`, `Function`,
`importScripts` and a string timer, allowed in no row; none is called today. Mutations seen to
fail: `eval(` in `host/build/ui.mjs`, `new Function(` in `page/browser.mjs`, an `innerHTML` with
`${document.title}`, an `innerHTML` of a variable. A regex misses aliased calls, as the plan
says; step 0's run-time record is the check of the same rule.

Step 5a (commit `ca6cffa46`): `siteFile(reference, base)` in `page/static-asset.mjs` resolves a
site path against a base and returns null unless the result's href begins with the base; the
page's recipe reads (`site/image-build.mjs`), a build's `SOURCE` files (`site/build-worker.mjs`)
and `http@0`'s site paths (the broker's `target`) use it. `test/static-asset.test.mjs` holds 24
spellings against an https and an http base, each resolved under the base or null; with the
prefix check removed it and the broker's site-path test fail. L7, by source and not run in a
browser (no probe was written, as asked): the parser's check (`recipeFileName`) accepts
`/https:HOST/Dollyfile-x`, `/http:HOST/Dollyfile-x`, `/C:/Dollyfile-x` and
`/javascript:Dollyfile-x` (no `//`, no `..`), and the old resolution in `image-build.mjs` made
the first `https://HOST/Dollyfile-x` from a page served over http and the second
`http://HOST/Dollyfile-x` from one served over https: a fetch outside the HTTP policy, without
cookies (`credentials: "same-origin"`), redirects refused, readable only with CORS. Each now
resolves to nothing. The runtime and process Worker bundles do not include these call sites
(rebundled: same digests). After it `custom-session-browser.mjs`, whose rebuild reads the
custom recipe's `FROM` and `INSTALL` recipes through `siteFile`, passes in Chromium (45.9 s) and
Firefox (50.9 s): `logs/implement-5a-custom-session.log`.

Step 0 in part: `test/perimeter-browser.mjs` holds the plan's five configurations. A hostile guest
drives its session's modules with a marker and the URLs of two 127.0.0.1 listeners (one 404
without CORS, one answering with CORS); the test records the browser context's requests and
responses, in Chromium also every request DevTools sees (a connection of the test's on a
debugging port that attaches to every target and, recursively, its Workers; Playwright's own CDP
sessions cannot reach nested Workers), what arrives at the listeners, every write to a sink that
takes code, markup or a URL, and every element added that loads or navigates. The three records
of requests must agree.

- (b), run first, passes today in both browsers: the site's `system` with every module
  `host/manifests.mjs` lists (asserted), no policy (the site's admits every URL), the page's
  cookie set for its host. The requests of curl, amy and a build's `SOURCE` row reach the
  listeners (a redirect followed, an `Authorization` header preflighted and refused, a `Cookie`
  header dropped) and nothing else does; none carries the page's cookie or a referer. An `html@0`
  document whose every URL is a listener's shows and closes without a request. `build@0` recipes
  whose `FROM` or `INSTALL` name a listener (`///host`, `/\host`, `http://`) are answered 400
  before any request; a `SOURCE /\host/...` row reaches nothing (the recipe tokenizer reads `\` as
  an escape, so it is the own site path `/host/...`, which the catalog does not publish).
- (c) the site's `default` with `{ rules: [] }` holds; (a) without a policy, (d) a page of one's
  own calling `boot()` with `default`'s modules but `nena@0`, and (e) the same with an `http`
  option whose one rule admits the CORS listener FAIL UNTIL STEP 1, as the plan says they must:
  `amy server` reaches the listeners (H1; in (e) only the admitted one), in Chromium and Firefox,
  all three records agreeing. With H1's two assertions set aside, all five pass in both browsers:
  no other request beyond the page's own served files, no sink write (HTML, URL, Worker,
  `window.open`, `document.write`, `eval` and `Function` called from a page file) carrying the
  marker or a listener's origin, no added element loading another origin, the title unchanged.
  The script there: `amy` (two listeners and another directory of the page's origin), terminal
  OSC 8, 0, 2, 52, 7 and markup, a download named with markup, `nena` with names that are no
  module.

Logs: `work/arch03-evidence/logs/implement-0-*.log`. Not in it yet: a guest that drives gpu,
audio, microphone, touch, console, dso, stack, sockets, pty and threads (present in (b) and
started, not driven); the C program of the image's `cc`; `upload`, `snapshot` and `nena enable`
of real modules.

The lead on a hostile catalog's image names (`page/packaged-snapshot.mjs` `importMetadata`),
settled by reading on 2 December, 06:10 to 06:20: not a hole, no test or fix. Only packages@0
reads a catalog the page did not choose (`host/packages/worker.mjs`: the directory the guest
names with `amy server`, any string without NUL). Every other caller reads the page's own catalog
(the site's, or the embedding's `images`), and the runtime Worker takes only a name that catalog
has (`imageDefinition`). From the guest's catalog the name becomes
``new URL(`dist/dolly-${image}-system-snapshot.json`, directory)``, a path reference: no name gives
it another scheme, host or port. `..`, `%2e%2e`, `\` and `?` move it to any path and query of the
directory's own origin; `%2f` stays encoded, which a prefix rule refuses (19 names, URL parsing
only: `work/arch03-evidence/probes/catalog-image-names.mjs`, `logs/catalog-image-names.log`). That
URL as resolved is the one the page's policy admits and the one fetched (`judgedFetch`:
credentials omitted, redirects an error, the body bounded), and the guest that names the
directory already chooses its origin and path, so the name reaches nothing the directory does
not; without `http@0` this is H1, which step 1 closes. Nothing is written with it: for another
directory the pack store is `noStore` (the real one names its files by digests in any case); packs are
fetched by their checked 64-hex digests; the error that names the image becomes an errno. Seen on
the way, not run: packages@0 ignores a rule's `relay` (`packages-admit` returns only the limits)
and fetches a relayed origin directly, so such a directory would not be read; a gap of
function, not of reach.

What is left: the rest of step 0 (above), steps 1, 2, 3 and 6, for an implementer (the two
holes, then the documents, the hostile-kernel fixture); three owner decisions (D1 to D3: `amy server` without `http@0`, what a
build may reach, a rebuild route's added modules); and the rest of the audit, section 6: the
kernel exports and mailboxes one by one against hostile values, gpu, dso, threads, sockets, pty,
console, touch, audio, session import, storage across versions, the demos' page scripts.

## State, 2 December 2026, 08:20 JST: the owner's decisions; D1, D3, D4 done on `fix/arch-03`

The owner answered PLAN.md's four decisions (`tasks/20261201-211443-owner-decisions`): D1, D3 and
D4 yes; D2: "I want the builds to be flexible and convenient, the important part is when running
the actual image" (no `--reach`; H2, B1 and B2 accepted; `tasks/20261201-200819-arch-03-01`).

- D1 (H1): `4e2471ca5`, `tasks/20261201-143005-packages-network`. The perimeter ledger passes in
  Chromium and Firefox.
- D4 and the perimeter text in AGENTS.md: `647c69825`.
- D3: a rebuild route builds its image in a build Worker of its own (`site/image-builder.mjs`,
  the build's modules) and the tab then boots the built artifact with the modules its recipe
  declares; the session Worker no longer builds and runs in place (`site/build-worker.mjs`'s
  run-in-place path, `page/worker-image.mjs`'s `finish` and the `buildHost` export are gone).
  build@0's panel says which modules the opened image's tab gets. Test first:
  `test/image-network-browser.mjs` rebuilds `default` and requires exactly its declared modules
  (it failed with `dso@0`, `http@0`, `stack@0`, `threads@0` beside them); then passes in both
  browsers. `test/host-modules-browser.mjs` asserted the old sets and now asserts the declared
  ones (its images still compile and run their C programs without the build's modules).
  `demos/studio/test/studio-browser.mjs` checks the opened tab's modules against the panel.
  Verified: source 479/479, artifacts 28/28, the core browser suite (59 files, Chromium and
  Firefox; `npm-browser.mjs` among them, which packages this checkout and runs `dolly-build`), and
  the demos that boot rebuilt images: studio, emacs, pi, tools, rust, tmux, llvm (the GPU demos
  blender, godot and xonotic not run: they need a GPU window).
- Left for the next round, with arch-06's seed: `dolly_bootstrap_finish` has no caller now; it
  leaves `abi/dolly-image-0.wat` and `kernel/dolly.c` then (the image contract is in every
  image's build ID), and `test/dolly.artifacts.mjs` drops its one exception. Also then: the
  pinned documents (`docs/browser-boundary.md`, `docs/packages.md`) and amy's EACCES message.

## State, 2 December 2026, 09:04 JST: step 6, the hostile kernel, first stage

`test/hostile-kernel-browser.mjs` with `test/fixtures/hostile-kernel.mjs`: the runtime Worker's
code is served with its kernel behind a JavaScript stand-in (the one statement that makes the
kernel, in the bundle and in `page/worker-image.mjs`, which the site's build Worker imports). Told
by the test, it attacks one surface at a time with values of the kernel's own types (read from
`dist/dolly.wasm`): each of the 20 mailboxes (hostile bytes every 20 ms: the listeners' URLs, the
marker, markup, words at and past memory's end), each of 16 groups of exports (half their calls
return hostile values) and the 13 imports (called with hostile arguments). A session of `default`
on the site, under `{ rules: [] }`, with every module nena gives enabled, takes the surfaces in
turn until one ends it; a fresh one takes the next; last, all at once without a policy. The shared
ledger (`test/perimeter.mjs`, moved out of `perimeter-browser.mjs`) holds after each: nothing
reaches the listeners under `{ rules: [] }`, nothing carries the page's cookie or a referer, no
sink takes a hostile value, the page stays and either runs on or ends with its notice.

Passes in Chromium and Firefox (37 attacks each, about 3 minutes). The surfaces that ended a
session, the same in both: the terminal's and nena's mailboxes (the kernel itself trapped on the
bytes written into its memory: the attacker's own end), the display's (the provider refused
"an invalid framebuffer"), the input's and the terminal's exports (the terminal refused a hostile
status), the process exports (the supervisor refused "unknown event 0"). Every other surface left
the session running. `perimeter-browser.mjs` passes on the shared ledger in both browsers.

Not covered by this stage: the bytes are random, not well-formed records, so a provider that
checks a record's frame first never parses a hostile body (the HTTP request record with a
listener's URL, a GPU packet, a session transfer); a second stage writes well-formed hostile
records from each module's WAT layout. The process Workers' view of the kernel (dso, stack, the
gate) is not wrapped. The build Worker's kernel is wrapped but not attacked.

## State, 2 December 2026, 08:27 JST: what waits for the next round, on branch `round/arch-03`

One commit on `round/arch-03` (from `integrate/2026-12-02`), for the next seed round, untested
until then: `dolly_bootstrap_finish` leaves `abi/dolly-image-0.wat` and `kernel/dolly.c`, and
`test/dolly.artifacts.mjs` loses its exception; amy's EACCES message names `http@0` beside the
policy (`programs/commands/amy.c`, a seed input); `docs/browser-boundary.md` (what crosses, the
packages edge, the rules for the guest's requests, sinks and builds, the perimeter test),
`docs/packages.md` (`amy server` needs `http@0`) and `docs/embedding.md` (no `http@0`, no request);
`Dollyfile-dolly-docs` repinned and the 12 recipes that install it after it.

## State, 2 December 2026, 14:34 JST: step 6, second stage (well-formed records)

`test/fixtures/hostile-kernel.mjs` now also sends each provider that takes a request a well-formed
hostile one, in its contract's layout, from memory the kernel's own `malloc` gives: `records:http`
(dispatches of listener URLs, a URL with credentials, scheme-relative, site paths with `..`,
`javascript:`, `data:`, `file:`, with forged Cookie, Referer, Origin, Authorization and Host lines),
`records:html` (OPEN of a document in which every element that could load or run something names
a listener: img, srcset, script, javascript: link, form action, iframe, stylesheet, @import, CSS
url(), meta refresh, base, svg image, object, embed, video, input image, table background; then
ANSWER and CLOSE), `records:download` (hostile names: traversal, markup, RTL override, dotfiles,
device names, 300 bytes; markup content; CLOSE and ABORT) and `records:packages` (index and
snapshot requests for a listener's directory, scheme-relative, `javascript:` and traversal names;
the fixture consumes and cancels as the kernel does, so the provider takes the next). The test now
also requires no download without the user's click, and that the policy judged the HTTP and the
packages records (its refusals in the console name them).

Passes in Chromium and Firefox (41 attacks each, about 3 minutes): every record surface left the
session running; the ledger held after each; the policy refused the HTTP records (one judged per
2 s: admission takes one at a time and the fixture does not acknowledge the slots) and the package
directories (4). Not covered yet: well-formed GPU packets, session transfers, uploads, the
clipboard, the microphone and nena's switches; the process Workers' view of the kernel; the build
Worker's kernel under attack.

## State, 2 December 2026, 15:15 JST: step 6, nena's switches among the records

`records:nena`: a lease opened on nena's device, then ENABLE and DISABLE packets
(`dolly_device_header` and body, by `env.dolly_nena_dispatch`) for modules the page has, names it
has not, markup and `../nena`, and nena's own DISABLE. The fixture now reports how many records
each provider took to the page; the test requires nena's to be some. Chromium and Firefox pass
(about 3 minutes each): HTTP 20 taken (1 refused by the policy, the rest refused by the broker's
own checks: schemes, credentials, methods), HTML 12, download 11, nena 8, packages 20 (2 refused);
every record surface left the session running, and the ledger held.

## State, 3 December 2026, 00:43 JST: step 6, the microphone, clipboard, upload and session records

`test/fixtures/hostile-kernel.mjs` gains four well-formed record surfaces, each in its module's
contract (the WAT's layout), and a helper for leased devices' packets that nena's record now
uses too: `records:microphone` (an OPEN, the browser's own prompt deciding, then READ, STATUS
and CLOSE with forged scopes and sequences, frame counts past MAX_FRAMES and body lengths the
packet does not have), `records:clipboard` (a copy as the kernel makes one: text naming the
listeners, LENGTH sometimes past the capacity, COPY advanced), `records:upload` (requests,
cancellations, acknowledgements of chunks never published) and `records:session` (chunks of a
save the page did not ask for, lengths past the transfer capacity, total sizes past any quota,
hostile bytes in the transfer range, ends of requests). The test also requires that no file
picker opens without the user's click, as it requires of downloads.

Written and parsed, not yet run: it needs a runtime and the `default` image of this round's
libc (night-1201 once round 1's images are built). Still to write: GPU packets (its BATCH
encoding, quotas of buffers and textures); the process Workers' view of the kernel; the build
Worker's kernel.
