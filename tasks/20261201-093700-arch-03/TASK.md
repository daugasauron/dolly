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

Left:
- Step 6: well-formed GPU packets (the BATCH encoding, the buffer and texture quotas); the process
  Workers' view of the kernel (dso, stack, the gate), not wrapped; the build Worker's kernel,
  wrapped and not attacked.
- Step 0: the perimeter test's guest does not drive gpu, audio, touch, console, dso, stack or
  threads, nor run a C program of the image's `cc`.
- The plan's section 6, not looked at: session import, storage across versions, the demos' page
  scripts.
- Seen, a gap of function and not of reach: `packages@0` ignores a rule's `relay`, so a relayed
  directory is not read.
