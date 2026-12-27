# Development

Host tools: Node.js, Git, Chrome, Python 3, a C compiler. None of them is part of the sandbox.

```sh
npm ci
npx playwright-core install firefox
npm run build:runtime              # the seed, and the pinned kernel
npm run image -- default           # an image and what it needs
npm run dev -- default             # serve this checkout (DOLLY_PORT)
```

## What to run after a change

```mermaid
flowchart TD
  E{"what changed?"} -- "scripts, Node code" --> T1["npm run test:source"]
  E -- "page JavaScript" --> T2["reload; npm run test:core"]
  E -- "kernel C" --> T3["npm run build:kernel;<br/>npm run image -- default;<br/>npm run test:core"]
  E -- "a recipe or its sources" --> T4["npm run image -- IMAGE"]
  E -- "seed: headers, Slop, commands, libc" --> T5["every image rebuilds: a round"]
  T1 & T2 & T3 & T4 & T5 --> M["before merging:<br/>npm run test:browser, npm run test:demos"]
```

- Image builds rewrite the SHA-256 pins in `Dollyfile*`; commit them.
- `npm run image -- IMAGE --plan` says what would rebuild.
- `npm run build:kernel` compiles `kernel/` in Dolly, pins the result and serves it;
  `build:runtime` alone serves the pinned kernel, whatever the sources say. A changed
  kernel makes every image stale: for a local check, build the images you exercise.
- `scripts/core-impact.sh` says what a branch rebuilds.
- Browser tests run headless in Chrome and Firefox (`test/*-browser.mjs`,
  `demos/*/test/`); never on the display of someone's desktop.
- A change to the page's input (`host/input/input.mjs`) runs, before a merge, the
  tests that drive it, each alone in each browser: `shell-browser`,
  `input-keys-browser`, `phone-browser`, `touch-browser`, `pointer-browser`,
  `demos/sdl2/test/sdl2-browser`, `demos/desktop/test/desktop-phone-browser`,
  `demos/desktop/test/desktop-text-browser`.

## What rebuilds an image

An image is reused while its metadata, `dist/dolly-IMAGE-system-snapshot.json`,
still matches all of these
([`scripts/build-system-snapshot.mjs`](../scripts/build-system-snapshot.mjs)):

- the image build ID: the seed, `dist/dolly.data`, and the process-side
  contracts programs are built for ([`scripts/write-build-id.mjs`](../scripts/write-build-id.mjs));
- the kernel that built it (the runtime build ID: the image build ID and `dist/dolly.wasm`);
- every recipe of its closure, by SHA-256: a recipe pins its `SOURCE` files and
  the recipes it imports;
- its host requirements;
- its inputs: each image it reads (`FROM`, `INSTALL`, `USE`, `COPY`), by that
  image's recipe and the SHA-256 of its snapshot.

The page is not among them. So a seed or kernel change rebuilds every image,
and a recipe change rebuilds its image and every image whose closure holds it. Every image but a few dozen descends from `system-build` by `FROM` and
runs its Dollyfile engine, Slop and `cc`: a change to one of them rebuilds
nearly everything, though most packages come out byte-identical.

## A release

```mermaid
flowchart LR
  R["round: every image,<br/>both browsers"] --> PKG["package-pages.sh<br/>sealed release"]
  PKG --> CHK["release-checklist.sh"]
  CHK --> TAG["tag vX.Y.Z,<br/>GitHub release + seeds"]
  TAG --> NPM["npm packages"]
  TAG --> CF["Cloudflare Pages:<br/>every published version"]
  CF --> SH["later: more demo videos<br/>(--showcase)"]
```

- The version is one line, [`page/version.mjs`](../page/version.mjs); no recipe
  holds it, so a version bump rebuilds nothing.
- Each demo with a card on the front page has a recording that links to it, or the release's notes name it as
  missing: the checklist lists those without one before the tag.
- A published version never changes but by its recordings page, `agents/`, whose videos may be added
  later; a fix is a new version. The videos are assets of the GitHub release
  `showcase-videos`, listed by SHA-256 in `sites/slopshare.dev/agents/videos.sha256`. Each lives at
  `/vX.Y.Z/` beside the others until Pages' 20,000-file limit retires the oldest.
- The round ([`scripts/round.sh`](../scripts/round.sh)) commits the pins it
  changes with its stage's minutes: `git log --grep='^Round stage' vA..vB`
  lists a release's rounds and their times.
- The round builds and pins the seeds before the catalog, which any new seed makes stale:
  `kernel` (minutes), then `compiler`, the compilers' fixed point (hours, for a release only).
- Between releases a round covers the images named in
  [`config/round-images.txt`](../config/round-images.txt) and what they need, then those of
  [`config/round-images-later.txt`](../config/round-images-later.txt):

  ```sh
  DOLLY_BUILD_IMAGES="$(paste -sd, config/round-images.txt)" scripts/round.sh seed kernel images lint suites gpu
  ```

  It proves the core and what its tests reach with those images; each test that needs another
  image is printed as skipped, with that image's name, and so are the catalog's menu and npm
  tests. It says nothing of the images left out: they are stale, and their recipes' source
  pins may be old. `npm run image -- IMAGE` pins and builds one of them. `round.sh verdict`, which a release needs, accepts a whole catalog only.
- [`scripts/release-checklist.sh`](../scripts/release-checklist.sh) checks
  everything it can, then prints the steps that publish: it never publishes
  itself.

| Part | Code |
| --- | --- |
| Images | [`scripts/build-image.mjs`](../scripts/build-image.mjs) |
| A sealed release | [`scripts/package-pages.sh`](../scripts/package-pages.sh) |
| The Pages deployment | [`scripts/export-cloudflare-pages.mjs`](../scripts/export-cloudflare-pages.mjs) |
| npm packages | [`scripts/package-npm.mjs`](../scripts/package-npm.mjs) |
| Serving a release | [`scripts/serve.mjs`](../scripts/serve.mjs) |

Issues live in [`tasks/`](../tasks/README.md).
