# Every upstream program at its latest version, unless a pin has a real reason

- STATUS: CLOSED
- PRIORITY: 285
- TAGS: upstreams,ports,0.1.11

## Step 5 left the core round of 16 December

Its verification on round 11p (work/lanea-step5, upgrades/step5-verify): phase 1 built at 09:24
(the runtime, system-build, system, default, cc, threads, python, janis, typescript, zig, zig-llvm,
ghostty-build). Phase 2 failed at 09:59 before any Rust image: prepare-codex-sources.py patches
vendor/i18n-embed-fl-0.9.4 (fl!'s HashMap order), and Codex 0.175.0 vendors 0.10.1. The patch applies
to 0.10.1 unchanged (offset 5); the version is 0.10.1 since 5b672987c, on upgrades/step5-on-11p.
Unverified: no phase 2 build or test ran. Step 4 is in the round; step 5 is the next round's, rebased
on this one's result (phase 2 then about 3 h on the hugebuild slot, the tests about 1 h).

## The three the owner named, rechecked (17 December 2026, 06:01)

- Pi: pinned 1.8.0 (`pi-coding-agent@1.8.0`); npm has 1.10.0 (11 December).
- Codex: step 5 moves it to 0.175.0 (next core round); upstream's latest is rust-v0.178.0
  (15 December). Take 0.178.0 in step 5's rebase if its vendored crates stage as 0.175.0's do.
- Ladybird: pinned 48f845b3b, a commit of 14 June 2026; master is eeef4be3a (16 December), six months
  on. Its update goes with tasks/20261216-122005-ladybird-on-whitney (UI/Gtk, the frontend's model,
  is upstream's of 2026: read at the pin, it is there).

## For the owner: steps 4 and 5 as one core round (lane A, 15 December 2026)

Steps 1 to 3 are on main or in round 11p (step 3: d074a7303). What is left rebuilds every image.

**A contract addition comes with it: libcurl's URL API** (step 4, 7c6d86264). Git's security
releases of 23 October (2.55.1, 2.56.1 and back to 2.51.3) take a URL's user name and password
out with `curl_url()` before comparing it with the effective URL, wherever the curl headers say
7.62 or later; Dolly's say 8.24, and host/http/libcurl.c, the http module's C library, had no
URL API, so git-remote-http did not link. It now has `curl_url`, `curl_url_dup`,
`curl_url_set`, `curl_url_get` and `curl_url_cleanup` for a whole URL with its user name and
password apart; any other part, and any flag, is refused with `CURLUE_UNKNOWN_PART`. No import
changes. test/fixtures/libcurl-contract.c (network-browser) checks it in Dolly. The other ways
were Git 2.55.0 without the fixes, or a patch to Git's git-curl-compat.h.

Both branches are on round 11p's branch (round/seed-10 1ec9ad72c), not merged:

- `upgrades/step4-on-11p` (679a4007c): fetch-iosevka.sh keeps each Iosevka and fontTools pin's
  files in a directory of their own (first: below); zlib 1.3.2 to 1.4, curl 8.21.0 to 8.24.0,
  Git 2.55.0 to 2.56.1 with libcurl's URL API (above), One True Awk (6 November), stb, Neatvi
  20 to 21; CMake 4.4.3 to 4.5.1 (its recipe now exports /usr/share/cmake-4.5: the upgrade had
  left 4.4's, and the image failed), libuv 1.52.1 to 1.53.0, Neovim 0.12.5 to 0.12.7; Iosevka
  Term 34.8.0 to 34.9.2.
- `upgrades/step5-on-11p` (d91dd3a17): Emscripten 6.0.8 to 7.0.4 (the kernel's external
  toolchain), mimalloc 3.4.1 to 3.7.2 (the libc's allocator), Zig 0.17.0 to 0.17.1 with
  libghostty-vt 1.0.2, Rust 1.98.1 to 1.99.1, WAMR main of 9 December, Codex 0.153.4 to
  0.175.0. Codex moved here from step 4: 0.175 asks for Rust 1.99.

What rebuilds and how many passes (`scripts/core-impact.sh` against round/seed-10):

- Step 4: every image (zlib is in system-build), in one pass: nothing in it feeds the seed.
- Step 5: every image, in two passes. mimalloc is in the libc the seed compiler is built
  against, so the second pass is the compiler's fixed point. Rust 1.99.1 is built in the first
  from the 1.98.1 seed and becomes the seed, so the second can carry Rust 1.100.1
  (`wip/rust-1.100`, prepared), which bootstraps from 1.99.1. Emscripten rebuilds the kernel,
  so the whole suite and the GPU stage decide.
- Together: two passes, the first carrying both steps. Apart: three.

Why each is worth it:

- curl, Git, zlib, Awk: the network client, Git and compression of every image. curl and Git
  put fixes, security ones among them, in most releases; these are three curl releases and a
  Git minor release behind.
- WAMR: 94 commits, among them the fixes of the nine advisories of 18 November.
- Codex: the agent people run, 22 minor releases behind. It needs Rust 1.99.1, which every Rust
  package then builds with.
- CMake, libuv, Neovim: the CMake every CMake port builds with, and Neovim's patch releases.
- Iosevka, Zig 0.17.1 and libghostty-vt 1.0.2: the terminal every image has.
- Emscripten 7 and mimalloc 3.7: they keep the kernel's toolchain and the libc's allocator
  current. No Dolly bug is known that they fix, and they are the riskiest (the kernel; every
  allocation): they could wait for a later core round.

The cache fix first on step 4: every tree links `.cache/fonts` to one directory, and
fetch-iosevka.sh wrote fixed names there, so a tree on step 4's Iosevka replaced the files a
round on main's reads (15 December, 03:02 to 03:44; round 11p had read its fonts before). Each pin pair
now has its directory: `.cache/fonts/iosevka-COMMIT-fonttools-VERSION/` (fontTools 4.68.0 and
4.69.1 subset the page's font differently, 34,160 against 34,612 bytes).

Step 4, built and tested (lane A's slim tree at 679a4007c, on 11p's images; evidence
`work/evidence-2026-12-15/upgrades-step4/`): the 46 images its tests reach, from system-build
through default, cc, curl, git-http, zig-build, ghostty-build, display, cmake, cmake-build and
nvim, built without a failure once the two fixes above were in. Headless, both browsers each,
all passed: at the tip, core, network (with libcurl-contract's URL checks) and shell; before
the URL API (cb6cb3ee2), pager (Git), terminal and display (Iosevka), cmake and its amy cases,
neovim and its amy cases. default and the core amy
test need the whole catalog (the welcome text names python; the applications list): the
round's. core passed alone; beside two other test units and 11p it once ran past its 120 s.

Step 5 is not built here: Rust and Codex need the integrator's hugebuild slot, Emscripten a new
kernel, mimalloc the seed. Its preparation checked on the host: Codex's staged tree passes a
native `cargo check`, the Rust patches apply with --fuzz=0 to 1.99.1, mimalloc passes a host
test of 24 threads, WAMR's objects build.

## Paused: Chromium (owner, 10 December 2026, 08:10)

"Chromium and everything chrome related is PAUSED. Do not work on it." The Chromium 159 port
session is not done, nor V8 and Chromium's HSTS list, which follow it. (Chrome as the browser the
tests run in is the harness, not this.)

The owner, 08:15: "I guess it's good to keep the test harness chrome up to date." The harness:
Google Chrome 156.0.8078.47 (apt's candidate and the stable channel: 159.0.8154.58; the upgrade
needs the owner's sudo) and playwright-core 1.63.0 with its Firefox 155 (npm: 1.65.2). Both move
between rounds, before 11b's suites, not under an agent's ten-run series. Held (owner, 08:22:
"Lets hold chromium test harness upgrade"): Chrome stays at 156, Playwright with it.

## State (9 December 2026)

Open. The owner, 9 December: "I want an audit of all programs that checks whether they should get
updated. This includes pi, codex, ladybird etc. Boring time consuming work but I want it done. Some
packages are pinned at old versions for real reasons, but in general I want only the latest, as
long as it makes sense."

The inventory is the licences page's (`scripts/upstreams.mjs` `upstreamInventory`: every
`upstreams.json` row, its pinned version or commit, and the npm packages of each npm tarball). Each
row gets: pinned version, latest release upstream (registry, tags or releases), and a verdict:
updated (commit, the images rebuilt and their tests), kept (the real reason, e.g. a seed or compiler
coupling, a port patch that upstream breaks, a release that regressed), or a later round's (why).

First pass (9 December, 19:55; `work/upstream-audit/`): `inventory.mjs` lists main's inventory (481
rows: Pi's npm tree 120, amy-categories' tiles 37, Neovim's parsers 6, 318 single upstreams);
`latest.py` asks GitHub (gh api: latest release, highest stable tag) and GitLab instances (tags by
version) for the 318; `compare.py` writes `compare.tsv`. Its statuses are a heuristic, not verdicts
(tags such as GTK's MULTIHEAD_MERGEPOINT, SDL3's releases for SDL2, CPython's alphas): 76 current,
17 behind a patch, 55 a minor, 33 a major, 18 pinned to a commit, 49 unparsed, 61 off GitHub and
GitLab (Chromium, Go, Rust crates, Wine, Blender), 9 without a release or with an error. Named by
the owner: Pi 1.0.3 (npm 1.8.0, 3 December), Codex (no pinned version in the inventory; upstream
rust-v0.175.0), Ladybird (commit 48f845b3b4c2; upstream 2026.50.0, 8 December).

## Done when

- Every row of the inventory has its pinned and latest version and a verdict here.
- The updates are merged, built in a round and their tests pass; each kept pin's reason is written
  next to the pin (recipe comment or upstreams.json), so the next audit does not redo it.

## Verdicts

| Upstream | Pinned | Latest | Verdict |
| --- | --- | --- | --- |
| Pi (`@earendil-works/pi-coding-agent`, with pi-agent-core and pi-ai) | 1.0.3 | 1.8.0 (npm, 3 December) | Updated on `feature/pi-audit-2` (f0976f30d): `package.json` and the lock, `demos/pi/Dollyfile-pi`. It needed two things of Janis, `readline/promises` and `FileHandle.createReadStream` (Pi's read tool); then `demos/pi/test` 6 of 6 in Chrome and Firefox, and Pi on the desktop ran the Opus re-check of the pi-fable-audit task. Its catalog knows claude-fable-5-2 and claude-opus-5-5. Its npm tree (the inventory's 120 rows) is the lock's for 1.8.0. |

## Closed (18 December 2026, 18:59)

Not done as a whole: the table above is the state; each update now goes with the change that needs it.
