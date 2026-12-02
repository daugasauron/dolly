# A cold boot is about 30 dependent request rounds, and fetches the whole 781 KB catalog to use one record

- STATUS: OPEN
- PRIORITY: 160
- TAGS: audit,performance,page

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

## State, 1 December 2026

The integrator's to do: the page fetches its image's own record instead of the 781 KB catalog, and starts the kernel's download beside its modules; measure the request rounds and bytes before and after. Not started.

## State, 2 December 2026: what the change reaches

Read for the change: the page uses the catalog for more than its record. `packaged-snapshot.mjs`
resolves every artifact an image is built from through it (`inputClosure`, `referenced`), the
session UI derives the identity from it, a rebuild needs `staticSources`, and packages@0's Worker
needs the whole of another directory's. A per-image record is therefore the image's input closure
(and its static sources), written wherever `dist/dolly-images.json` is: `scripts/build-image.mjs`,
`package-pages.sh`, the npm packager and `dolly-build`, and checked by `site-release.mjs`'s
verification. The kernel's early fetch is the page's alone. Not started: it is a packaging change,
for after the seed round.
