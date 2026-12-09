# AGENTS.md's perimeter wording against the modules that hold no import: mailboxes, and packages@0's fetch

- STATUS: CLOSED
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

## The owner, 1 December 2026

"arch-03: this is extremely important. I want a full fable audit/plan on how to solve this and
then an implementation in opus. This should be done *correctly* no shortcuts. I understand the
clipboard etc are "edges" but they are still "modular" and it's not close to as unsecure as it is
to be able to send HTTP requests or execute arbitrary Javascript, read files from the host etc.
etc. This is important."

## State, 5 December 2026

The audit and plan are `work/arch03-evidence/PLAN.md` (outside git; probes and logs beside it).
The perimeter is the outer imports, the kernel exports the Workers call (83 functions the 17
modules' contracts declare, 22 of them mailbox addresses), the mailboxes, the Workers' messages to
the page, and the Node tool. The owner's decisions (`tasks/20261201-211443-owner-decisions`): D1,
D3 and D4 yes; D2 no `--reach` (H2, B1 and B2 accepted, `20261201-200819-arch-03-01`).

Done, all in main (`fix/arch-03`, `round/arch-03`, the step 6 commits):
- Step 1, H1 (`4e2471ca5`): `packages@0` reads another directory only with `http@0`
  (`20261201-143005-packages-network`). Step 2b, H3: a rebuild keeps the tab's HTTP policy
  (`20261201-202420-arch-03-02`); D3: a rebuild route builds in a build Worker of its own and the
  tab boots the result with the modules its recipe declares.
- Step 3, the documents: AGENTS.md's Hard constraints (`647c69825`), `docs/browser-boundary.md`,
  `docs/packages.md`, `docs/embedding.md`; `dolly_bootstrap_finish` left the image contract.
- Step 4: `test/dolly.artifacts.mjs` holds each module's JavaScript to exactly the kernel
  functions its contracts declare (this task's "what would settle it" for the exports).
- Step 5 (`4e36c9f18`): `test/browser-apis.test.mjs` counts each DOM and code sink per module;
  step 5a (`ca6cffa46`): a site path resolves under the image directory or to nothing.
- Step 0: `test/perimeter-browser.mjs`, the plan's five configurations, a hostile guest against
  two listeners, three records of the requests that must agree.
- Step 6 (`d8cac5e85`, `a2b64f473`, `1d1cf96c4`, `aa03ecf46`): `test/hostile-kernel-browser.mjs`
  serves the runtime Worker its kernel behind `test/fixtures/hostile-kernel.mjs`, which attacks
  each mailbox with random bytes, each group of exports and the imports, then sends well-formed
  hostile records of http, html, download, packages, nena, microphone, clipboard, upload and
  session; the ledger must hold after each.
Round 5 passed `perimeter-browser.mjs` and `hostile-kernel-browser.mjs` (46 attacks) in Chromium
and Firefox (`work/night-1201/build/round-seed5-browser.log`).

Done on `fix/arch-03-b` (5 December, on round 5's images; page, host and test JavaScript, no
kernel C; logs `work/arch03-evidence/logs/b-*`):
- Step 6, the rest. The fixture's `records:gpu` holds a conversation on a scope of its own, each
  request sent once the provider answered the last: OPEN (the largest surface, a small one,
  offscreen, none), CAPABILITIES, then BATCHes of a shader whose comment names the listeners and
  markup, one that fails on such text, buffers one past the device's largest and at 2^53 - 1,
  writes past a buffer's end, a draw into the surface with its capture, MAP_READ and READs inside
  and past the mapping, a texture at the mesh records' largest and one past it, 1024 samplers in
  a batch, releases of handles released or never made; WAIT, SHOW, INFO, LIMITS, then CLOSE or
  the scope cancelled; a fifth of the steps with a stale scope or a repeated sequence.
  `process:answers`: the process Workers' code is served with `decodeResult` behind
  `test/fixtures/hostile-process.mjs`, which asks the runtime Worker's fixture at start whether
  the attack is on (a process Worker never returns to its event loop) and then answers half the
  calls with sizes past the response's capacity, the deferred sentinel, negatives and zero, and
  fills the responses the gate copies with the listeners' URLs, markup and an OSC 8 link; the test
  starts commands meanwhile and requires some processes attacked. dso@0 and stack@0 take no value
  of the kernel (their calls never leave the process's Worker; dlopen's bytes are the process's
  own), so this is their view of it too. A rebuild route of `default` under `{ rules: [] }` has its
  build Worker's kernel attacked with every surface at once while it builds. `records:console`: a
  console the page opened whose kernel reads never run dry.
- That last one found a denial of service, fixed (`7e126dfd3`): console@0's Worker read a console
  until the kernel said it was empty, posting each transfer to the page, so the page's pause never
  reached it; with a kernel that always had more, the test's browser held 15.8 GB after 26 s
  (stopped by hand, `logs/b-console-flood-before.note`). It now reads at most the page's window of
  each stream a tick; the page then holds 4,194,331 bytes, Chromium and Firefox. Found on the way,
  fixed in the same commit: console@0 enabled by `nena` after boot never had the kernel (its kernel
  and supervisor came only with the image's restore), and `openConsole` threw.
  `console-browser.mjs` passes in both browsers.
- A second denial of service, fixed (`604e60d9b`): the page kept an HTTP refusal notice per
  distinct URL without bound (300 distinct refused paths of 4 KB, 300 notices); it keeps the newest
  64 (`probes/refusal-notices.mjs`; `http-refusals-browser.mjs` passes in both browsers).
- Step 0, the rest: in (b) the guest builds `test/fixtures/perimeter-guest.c` with the image's
  `cc` (and `stack-wrap`) and drives gpu (a shader naming the marker and a listener, one failing on
  them), audio, touch (labels of markup and URLs), threads (eight), dso (a library it loads) and
  stack@0 (200,000 frames); the page's `openConsole` runs a shell that prints an OSC 8 link and
  markup. Headless Chromium's SwiftShader device is lost as a surface draws ("Device was
  destroyed", then "A valid external Instance reference no longer exists", also in a plain session:
  `probes/gpu-draw-headless.mjs`) and Firefox headless has no adapter, so gpu's status is printed,
  not asserted.
- Item 4 (`b81894dd0`): `packages@0` reads a relayed directory through the relay; before, amy
  failed with EIO (`probes/packages-relay.mjs`, both browsers; `test/amy-browser.mjs` holds it).
- Section 6, read: session import (`site/session-file.mjs`, `site/sessions.mjs`,
  `host/snapshot/snapshot.mjs`): every field checked, the save streamed into the kernel a transfer at
  a time, a custom save's modules shown before import; nothing beyond "a saved session can carry a
  compromise". Storage across versions (every version is served on one origin): sessions are per
  version, offline caches and service workers per version path, packs named and checked by digest,
  `sessionStorage`'s inherited policies only narrow; the image cache, which every version shares,
  gives one finding, `20261205-034933-image-cache` (a rebuilt catalog image is used before the
  published one by later builds; persistence, not reach; documented). The demos' page scripts:
  one, `demos/pi/data-pi/public/main.mjs` (its theme from its own site, `?session=` validated by
  snapshot@0); the site's static pages hold no script but `site/route.mjs`. Nothing found.
- Also filed: `20261205-035015-gpu-objects` (gpu@0 counts only buffer, texture and query-set bytes:
  2^32 other objects a scope; DoS).
- Results: `perimeter-browser.mjs` passes in Chromium and Firefox (`b-perimeter-5.log`);
  `hostile-kernel-browser.mjs`, 50 attacks, passes in Chromium (`b-hostile-kernel-3.log`) and
  Firefox (`b-hostile-kernel-4.firefox.log`, `-5`): no request, sink write, download, file picker
  or navigation in any attack. In 4 of 7 Firefox runs (13:00 to 13:12, load 25 to 36 beside other
  agents) a fresh session after a hostile one stayed at "loading precompiled userspace snapshot"
  past `openImage`'s 30 s and the test failed there, before any new surface; its content process
  was near idle, so it waits on something rather than on the CPU. Not investigated: the pack store's
  Web Lock or origin-private storage held by the closed page's stuck Worker are the first guesses.
- `docs/browser-boundary.md` (Persistence: the image cache; Checks: the hostile kernel) and
  `docs/http.md` (relays) changed: `Dollyfile-dolly-docs` pins them, so the round's repin takes
  them; until then `test/platform-documents.test.mjs` fails on the stale pin.

Left:
- A lead, Tier 2: an `exited` failure's text is the program's (a C++ type and `what()`, about
  1 KiB) inside the page's own ended notice, which no guest can cover but whose words it chooses.
- Not attacked with well-formed records: audio@0 (its provider read: 4 streams, 64 buffers, 1 s
  each), display@0's frames and cursor, input@0 and touch@0 beyond random mailbox bytes.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. An audit finding not taken up.
