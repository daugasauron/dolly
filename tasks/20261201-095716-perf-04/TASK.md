# A cold boot is about 30 dependent request rounds, and fetches the whole 781 KB catalog to use one record

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,performance,page

## State, 5 December 2026

Done on `fix/perf-core` (`2a2eb1cb8` on `83518dadd`), page code only: no image rebuild, no new
file in `dist/`, the npm packager and `dolly-build` untouched. A cold start of `default` over
HTTP/2 went from 12 dependent request rounds to 5 in both browsers, and from 911 KB of JSON to
54 KB (measured below). Left: the merge, and the done-when's measurement on the public site once
a release carries it.

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, performance). Measured on the served
v0.1.9, headless, `work/audit-1201-evidence/perf/` (`boot.mjs`, `delay-proxy.mjs`,
`boot-summary.txt`, `compressed-sizes.txt`). The closed startup audit of 2026-11-12 used the same
method.

## What was measured

- `default` to a prompt, cold, served locally: 240 to 270 ms in Chromium, 542 to 573 ms in
  Firefox (433 ms on 2026-11-12). Warm: 185 to 225 and 267 to 299 ms.
- With 50 ms added to every request (HTTP/1.1 proxy): cold 1.60 s with production's `immutable`
  headers, 2.11 s with the release server's (4.09 s on 2026-11-12); warm 0.23 s and 1.73 s. The
  release server sends `no-cache` with ETags, so a warm visit there revalidates 156 URLs.
- A first visit is 204 requests and 6.92 MB (9.94 MB on 2026-11-12): packs 5.39 MB in 47
  requests, 32 of them under 4 KB; JSON 0.84 MB, of which the catalog is 780,715 bytes (507,196
  on 2026-11-12, 54% more; one record of 305 is used); the page's JavaScript 0.41 MB in 59
  files (479 KB raw, 154 KB gzip, 131 KB Brotli); Wasm 0.24 MB. The release server sends no
  `Content-Encoding`.
- The order, at 50 ms a request: the page's code, all 21 module manifests (`default` uses 8) and
  the catalog arrive before the runtime Worker is created at 530 ms; `dolly.wasm` and the image's
  metadata are requested only after the Worker loaded its own modules, at 950 ms; the packs, 8 at
  a time, take 500 ms.
- A warm start decompresses and hashes every pack again: `system` (136 MiB) spends about 410 ms
  on it in Chromium, 486 ms in Firefox.

## Why it is so

Unbundled ES modules and one file per manifest are the readable, cacheable form, and the page
has no build step for its own code beyond the process Worker's bundle. The catalog is one file
because the menu lists every image. Hashing packs on each start is the integrity check of bytes
the browser stored.

## What it costs

On a real network each dependent round is a round trip: about 30 rounds before a prompt. The
catalog grows with every demo and package (307 images), and every visitor of any image pays for
all of them; this is the one place where the demos' growth reaches a user of the core.

## The question

Does an image's page fetch its own record instead of the catalog (a per-image file the packager
already could write), and may the page start the kernel's download beside its own modules
(`modulepreload` or an early fetch)? Both keep the files as they are.

## What would settle it

The same measurement against the public site over HTTP/2 with real round trips (the audit
measured an HTTP/1.1 proxy only), then with a per-image record: the bytes and rounds before the
prompt.

## What changed (5 December 2026)

The reading of 2 December held that a per-image record has to be the image's input closure. That
is so for a build alone (`loadPackagedSnapshotMetadata`, `inputClosure`, `staticSources`); a start
reads its own record and nothing else of the catalog (`loadImageMetadata` checks the metadata
against it, the session identity is `image:sha256`). So:

- An image's own page (`IMAGE/index.html`, which `generate-routes` writes) carries the image's
  catalog record on its main element (`data-image-record`); `site-release.mjs` checks each against
  the registry. The page and the runtime Worker start the image from it and load no catalog.
  What reads more still loads the whole catalog: a rebuild, a custom image, a saved session, the
  sessions page, build@0's panel (`imageBuilder`), packages@0's Worker, an embedding's `boot()`.
- The pack store no longer reads the catalog: it keeps the records of this runtime's images and
  removes another runtime's. An image its directory drops keeps its packs until the runtime
  changes; a published directory never changes.
- The runtime Worker compiles the kernel as soon as the page prepares it, and the page prepares it
  only when it has every module the image requires: a start that lacks one still fails before
  the kernel's download (`test/host-modules-browser.mjs`).
- runtime@0's Worker side asks for the process Worker's three files as it starts, not once the
  image is restored.
- An image's own page preloads its modules' providers, their static imports and the runtime
  Worker's bundle beside the site's modules: the browser's cache answers the Worker's fetches of
  the same files.
- `test/default-browser.mjs` checks that `default`'s start fetches no catalog.

In both browsers on this tree (round 5's images) the browser tests `default`, `host-modules`,
`pack-store`, `site`, `embedding`, `csp`, `nena`, `session-save` and the studio demo's pass;
`process` and `core` need `build/`'s WAT fixtures, which the tree lacks (`work/perf-1205/tests.log`).

The 5 rounds left: the document; the preloads; the 21 module manifests `host/manifests.mjs`
imports (a JSON module has no preload both browsers honour); the kernel, beside the image's
metadata, the memory Worker and the process files; the packs.

## Measured (5 December 2026)

`work/perf-1205/`: `boot.mjs` (the audit's, against this tree), `h2-proxy.mjs` (HTTP/2 over TLS
that holds every request D ms; files `immutable` and pages `no-store`, as the public site sends
them; bandwidth unlimited), `matrix.sh` (Chrome 156 and Playwright's Firefox, headless, D = 0,
50 and 200 ms, 7 runs of a fresh profile, each cold and then warm), `summarize.mjs` (medians; a
round is the requests at 200 ms that start after a response of the round before arrived),
`ab.sh` (the base's page code and the change's served back to back). `default` on round 5's
images. A round was building beside it: load average 8-39 on 16 processors, which stretched some
starts by seconds (below); the rounds and the bytes do not depend on it. Each figure is two
medians, of two sets taken half an hour apart (`before`/`ab-before`, `afterb`/`ab-after`).

| Cold start of `default` | Chrome, before | Chrome, after | Firefox, before | Firefox, after |
| --- | --- | --- | --- | --- |
| Request rounds before the prompt | 12 | 5 | 12 | 5 |
| Packs start, 200 ms a request | 2.15-2.61 s | 0.95 s | 2.35-2.36 s | 1.16-1.40 s |
| Prompt, 200 ms a request | 2.96-4.21 s | 1.45-1.48 s | 4.08-4.13 s | 2.59-2.66 s |
| Packs start, 50 ms a request | 0.68-1.03 s | 0.38-0.56 s | 0.81-0.84 s | 0.57-0.74 s |
| JSON | 911 KB, 43 files | 54 KB, 41 files | same | same |
| The image's page | 1.8 KB | 7.6 KB | same | same |

A warm start is one round before and after: the page itself (`no-store`). The page grew by the
record (3.4 KB) and 37 more preloads; the JavaScript, Wasm and packs are the same bytes, fetched
earlier. With the record and the early kernel and process files alone (`aftera`) the start took
9 rounds.

Other findings:

- `default` is 6 packs (5.7 MiB) since round 5's packing: the 8 packs a start asks ahead no
  longer add rounds to it.
- Now and then a start stopped for 1 to 48 s between "loading precompiled userspace snapshot" and
  the image's entry, in both browsers, cold and warm, before the change and after it. In a cold
  start the wait lies before the first pack request, while the pack store opens origin-private
  storage and takes its Web Lock (`page/pack-store.mjs`); this machine's disks were busy with
  the round. It may be what `tasks/20261205-034353-firefox-boot-stall` (`fix/craft-perf`) sees
  at that step.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 5 December. An audit finding not taken up.
