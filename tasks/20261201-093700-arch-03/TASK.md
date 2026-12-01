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
