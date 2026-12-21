# Sketch: slopshare.dev opens in cher, with Ladybird showing what Dolly is

21 December 2026. Nothing here is built. Sizes are measured from round 21's catalog
(`work/night-1201/dist`); times are not measured (no browser may run beside round 21f) and say so.

## 1. Goal

- The landing page is a running Dolly: cher's desktop, a terminal, then Ladybird in a window with
  a document that explains Dolly by using it.
- Only the landing page changes. The demo videos page (`agents/`), the licences and sources page
  (`licences/`), the changelog and the image list stay static HTML, and the tribute line stays
  in static text. The live page links to them in two ways (section 5).
- First frame within a few megabytes, on a phone and a PC, from one image and one script.
- Nothing new in the kernel, libc or seed. One new recipe, one page-only host module, two
  demo-side edits.

## 2. What a first visit sees

### The bytes, and how they were counted

Pack sizes are `encodedByteLength` (the gzip a browser downloads) summed over distinct packs of
each image's `dolly-IMAGE-system-snapshot.json`; raw is `byteLength` (what the kernel holds).
File names inside packs come from decompressing the packs and reading their records.

| Set | Download | Raw | How counted |
| --- | --- | --- | --- |
| Page and Worker code, kernel, contracts | 0.43 MiB | 1.32 MiB | `work/rc0111/.../dist/dolly-offline.json`: its `page/`, `site/`, `host/`, `dist/*.mjs`, `dist/*.wasm` (176 files), zlib level 6. Upper bound: every module's files, not only the route's. `dolly.wasm` is 268 KiB raw, 92 KiB gzip |
| Terminal that display@0 lays over every session (`display` package) | 3.24 MiB | 7.36 MiB | 3 packs: `libdisplay.so` 0.69, DroidSansFallback 1.60, Iosevka SemiBold + NotoEmoji 0.95 |
| `default` (today's "start here") | 2.60 MiB | 6.70 MiB | 3 packs |
| `cher` as it is today (terminal, Ladybird, ImGui, amy-gui) | 71.70 MiB | 259.44 MiB | 16 packs |
| core + posix + cher-build + mojo-terminal + adele + enya + cher-session's layer | 4.32 MiB | 12.37 MiB | the seven packages' own packs; stands for an image not built yet |
| whitney-fonts (four Nerd Font faces) | 19.11 MiB | 56.16 MiB | 4 packs of 4.6 to 4.9 MiB, one face each |
| ladybird-whitney, the package's own files | 46.97 MiB | 188.28 MiB | 7 packs |

What Ladybird's 46.97 MiB is: `/usr/bin/ladybird` 30.50 (137 MiB of Wasm), ICU's data 12.81,
`ladybird.symbols` 1.69 (names for a trap, 14.8 MiB raw), NotoEmoji 1.25, URW fonts 0.41,
licences and pages 0.3.

An image's route carries its catalog records (`scripts/generate-routes.mjs`), so the 921 KiB
catalog is not fetched. The boot log's font is the 34 KiB `IosevkaTerm-SemiBold-page.woff`.

### Three launch sets

| | First frame (cher, bar, terminal) | Ladybird shows the tour |
| --- | --- | --- |
| A. `cher` unchanged | 75.4 MiB (71.70 + 3.24 + 0.43): everything loads before ENTRY | 75.4 MiB |
| B. New small image, whitney unchanged | 27.1 MiB (4.32 + 19.11 + 3.24 + 0.43) | 74.1 MiB |
| C. B, with whitney on the 0.38 MiB Iosevka SemiBold the terminal package already has, Ladybird without its symbols | **8.0 MiB** (4.32 + 3.24 + 0.43) | **53.3 MiB** (8.0 + 46.97 - 1.69) |

Recommended: C. Download time alone, by arithmetic: 8.0 MiB is 1.3 s at 50 Mbit/s and 6.7 s at
10 Mbit/s; 53.3 MiB is 9 s and 44 s. Restore, compile and Ladybird's start are not in these
numbers and are not measured: the existing tests allow Ladybird 180 s
(`demos/ladybird/test/ladybird-whitney-browser.mjs`). Measuring them is step 1.

A second visit downloads no pack: the pack store keeps them in origin-private storage
(`page/pack-store.mjs`).

### Why staged

`page/runtime-worker.mjs` restores every pack of an image before its ENTRY runs. So the image
must be small, and Ladybird must arrive after the first frame. The mechanism exists:
`amy install ladybird-whitney` through packages@0, from the page's own directory (no http@0
involved in that). The install is itself the demo: a browser engine added to a running system.

### PC, second by second (set C; times are targets to measure)

| When | On screen | Bytes so far |
| --- | --- | --- |
| 0 | The page's own static line (name, one sentence, links) and the boot log | 0.43 MiB |
| after 8.0 MiB | cher's desk and bar; terminal on workspace 1, half the screen | 8.0 MiB |
| +0 to 2 s | The terminal runs the tour's script: three lines of what this is, then `amy install ladybird-whitney` with its progress, and `cat /proc/memory` while it streams | streaming 45.3 MiB |
| install done | `ladybird file:///usr/share/dolly/tour/index.html` opens in the other half | 53.3 MiB |
| after | The visitor clicks through the tour; each link does something on the desk | on demand |

### Phone

The same image and script. cher shows each window as the whole screen below 700 CSS pixels
(`demos/cher/desk.mojo`, `NARROW`). The terminal fills the screen first. One difference, a
condition in the script: on a narrow screen Ladybird is not installed by itself. The terminal
prints a line and the keys panel has a tile, "tour in Ladybird, 45 MiB". Reasons: mobile data,
and the iPhone's memory (section 8). First frame is the same 8.0 MiB.

### On demand only

amy-gui, ImGui's example, the Nerd Font faces, `ladybird.symbols`, and every other package:
`amy install` from the terminal, enya or the tour.

## 3. The demo Ladybird shows

- Where: `/usr/share/dolly/tour/`, `FILE` rows of the new recipe, sources in
  `demos/landing/tour/`. Loaded as `file://` (Ladybird reads files here:
  `demos/ladybird/test/ladybird-browser.mjs` does). No network needed to show it.
- Size: under 40 KiB. One HTML file per step, one CSS file, no script, no images. Yellow on
  dark, the fonts the image has, square.
- Text: plain and short. Each step is one sentence and one or two actions.

Outline:

1. **This page is a file.** Ladybird was just installed into the system you are looking at.
   Action: open the folder of this document in adele.
2. **Programs.** Built from upstream sources inside Dolly. Action: a terminal runs `ls /usr/bin`
   and `amy list`.
3. **One memory.** The kernel, the files and every process are WebAssembly memory.
   Action: `cat /proc/memory`.
4. **Windows are files.** Action: `ls /dev/win`, then move this window with cher's keys; the
   keys panel shows what may follow.
5. **Host modules.** The only bridges to the browser. Action: `nena` lists them.
6. **One network edge.** Action: `curl` of an allowed URL, and one the policy refuses.
7. **Add a program.** Action: enya, then `amy install` of something small (`tree`, 0.11 MiB) and run it.
8. **Keep it.** Save the session with the page's chord (Ctrl+Shift+S); it reopens offline.
9. **More.** Links to the demo videos, licences and sources, the image list, the source
   repository, the talk Dolly is a tribute to. These are href's links (section 5).

How a link acts: a link of the form `cher:run COMMAND` or `cher:workspace 2`. Ladybird's
frontend is Dolly's own (`demos/ladybird/ui/`). It hands a `cher:` link, only from a `file://`
document under `/usr/share/dolly/`, to cher's existing command file (`/tmp/cher/command` and
SIGUSR1, `demos/cher/cher.mojo`). Every action is one a key already has. A page from the web
cannot use the scheme.

## 4. Phone and PC

Same: the image, the script, cher, the bar, the keys file, the terminal, Ladybird, the tour.

| | PC | Phone |
| --- | --- | --- |
| Windows | Tiled halves (`align`) | Each window the screen (`narrow()`) |
| Leader | Backtick | Swipe up from the bottom edge, a long press on the bar, or the page's keys button; the panel is a band of tiles |
| Workspaces | Leader, w, 1-9; a click on the bar | A tap near the number (24 CSS pixels' reach) |
| Text input | Keyboard | input@0's bar: Keyboard, Esc, Tab, Ctrl, arrows |
| Ladybird | Starts by itself | Starts on a tap |

Tested today: `demos/cher/test/cher-touch-browser.mjs` (Pixel 7 size: full windows, the bar by
finger, the long press) and `phone-shell-browser.mjs`. Not tested: Ladybird's ImGui chrome and
page scrolling by finger, and the terminal with the phone's keyboard under cher.

No shortcut uses Escape, F11, Ctrl+Alt+Fn or Super. No drag and drop. Copy and paste stay
`/dev/clip`.

## 5. href and the static pages

### Two ways to the static pages

1. **The page's own line.** The landing page is an embedding page of its own: `boot()`'s
   element, and under it one line of static HTML with ordinary links: Demo videos, Licences and
   sources, Images, Changelog. It is not in the canvas, nothing in Wasm can draw over it, and it
   works before boot, without JavaScript, and where Dolly cannot start. The tribute sentence
   stays in the page's static text and `<noscript>`. No module, no rule involved.
2. **href, from inside.** The tour's last step and the bar open the same pages from within
   Dolly.

### The constraint

AGENTS.md: "No value of the userspace reaches a browser sink that loads or runs code, markup or
a URL." Everything in Wasm is the attacker's.

### Options

| | What crosses | Rule | Notes |
| --- | --- | --- | --- |
| A. Named links, the user clicks the page's note | A name of at most 32 bytes, `[a-z0-9-]` | Holds as written | The page owns `{ name: URL, label }`. A name the table lacks is refused. The page shows its own note in a corner (as download@0's Save): the page's label and URL, a real `<a target="_blank" rel="noopener noreferrer">`. The user's click on it opens the tab. One note at a time; a new request replaces it |
| B. Named links, opened at once | The same name | Holds as written | The page calls `window.open(tableURL, "_blank", "noopener")` if the name arrives shortly after a press on the canvas. One click, but the request arrives after the event, so popup blockers decide (Safari is strict); a compromised guest can turn any click into one of the page's links. To measure before choosing |
| C. The guest gives the URL, the page checks its origin and shows it | A URL | **Needs the rule changed** | The path and query are the guest's: data leaves on a click, outside the HTTP policy's count |
| D. No module | Nothing | Holds | Only the page's line above |

### Recommendation: A, with D's line always there

The guest's value selects a row of the page's table and is never parsed as a URL, never
concatenated into one, never shown as text. What a compromised guest gains: it can make the
page offer links the page chose. No change to AGENTS.md.

Shape: `href@0` as a page-only module, like `build@0`: no kernel import, no mailbox, no kernel
code, no contract. It owns a reserved origin of the HTTP broker
(`host/http/local-services.mjs`): `GET https://href.dolly.invalid/NAME`, answered 204 for a
name in the table, 404 otherwise. Consequences:

- A program opens a link with `curl`. A document in Ladybird opens one with an ordinary
  `<a href="https://href.dolly.invalid/videos">`: the 204 leaves the document where it is.
  Ladybird needs no change for it.
- It exists only while http@0 is enabled, as build@0. The landing image has http@0 for Ladybird.
- The table is the embedding's: a new `links` option of `boot()` (`page/browser.mjs`, a
  resource the module reads). The site's landing route sets it; an npm embedding sets its own
  or none.

Review map row for `docs/browser-boundary.md`:

| Module | Channel | Authority |
| --- | --- | --- |
| `href@0` | reserved URL via `http@0` | Name one of the links the page listed (at most 32, names of 32 bytes); the page shows its own label and URL for it, one note at a time, and only the user's click on that note opens it, in a new tab with `noopener noreferrer`. No byte of the guest reaches the URL or the note's text |

A reviewer checks: the name is matched whole against the table's keys; the URL and label come
only from `boot()`'s option; nothing calls `window.open`; `test/browser-apis.test.mjs` gains
the one anchor; `test/perimeter-browser.mjs` and `test/hostile-kernel-browser.mjs` show a
hostile guest opens nothing and names nothing outside the table.

If the owner wants C instead, the rule would read: "No value of the userspace reaches a browser
sink that loads or runs code, markup or a URL, except through `href@0`: an http(s) URL of at
most 2,048 bytes whose origin the page's link list names, shown whole in the page's own text and
opened in a new tab with `noopener noreferrer` only by the user's click on that text." The
reviewer would then also check the URL parser, the origin match after normalisation, and accept
that each click can carry 2 KiB out. Not recommended.

## 6. Gaps today

1. **An image restores whole before ENTRY** (`page/runtime-worker.mjs`, `restore`). `cher` is
   71.70 MiB. There is no small cher image: `demos/cher/Dollyfile-cher-session` installs
   Ladybird, ImGui and amy-gui.
2. **whitney loads four Nerd Font faces at start** (`demos/whitney/whitney/text.mojo`, `FONTS`,
   `atlas.styled`): 19.11 MiB, 56 MiB of kernel memory. Ladybird's chrome names the same file
   (`demos/ladybird/ui/Chrome.cpp`). The 0.95 MiB `IosevkaTerm-SemiBold.ttf` is already in every
   session (the `display` package); `demos/cher/text.c` uses it.
3. **Ladybird is 47 MiB and its start time is unknown.** No test times it. Whether it runs in a
   threaded program's 512 MiB on an iPhone (`scarceMemory`, `host/runtime/runtime.mjs`) is not
   measured.
4. **The terminal runs only a shell**: `terminal [COLUMNS ROWS]` (`demos/mojo-terminal/terminal.mojo`).
   The tour needs `terminal COMMAND...`.
5. **No `cher:` links** in Ladybird's frontend (`demos/ladybird/ui/BrowserWindow.cpp`). Which
   upstream hook sees a link's activation before the navigation is not yet read.
6. **No href module, no `links` option** (`host/`, `page/browser.mjs`).
7. **The front page is the generated menu** (`menu.html`, `scripts/generate-routes.mjs`;
   `scripts/package-domain.mjs` adds the videos link). It has no place for a live route at the
   root, and no static fallback text inside a route (`terminal.html`).
8. **Ladybird by finger is untested**; so is the tour's script on a narrow screen.
9. **cher without a GPU adapter**: `cher` draws on the GPU, `cher-cpu` is a separate image
   (`demos/cher/Dollyfile-cher-cpu`). Whether one session falls back by itself is not read yet;
   a phone without WebGPU must still get a frame.
10. **The terminal package costs 3.24 MiB in a session that never shows it**: Ghostty's library
    and a 1.60 MiB fallback font, laid over every display@0 session (`host/display/terminal.mjs`).
    Left alone in this sketch: it is 40% of the first frame, and changing it is a display@0 change.

## 7. Steps

Each is page, demo or site only unless marked. None needs a core round.

| # | Step | Kind | Verified by |
| --- | --- | --- | --- |
| 1 | Measure today: `cher` in Chrome, Firefox and WebKit with the iPhone's room, time to first frame and to Ladybird's first page, peak memory of Ladybird's process (`/proc/memory`) | test only | new `demos/landing/test/launch-time.mjs`, prints the numbers; no pass mark yet |
| 2 | whitney: one face at start (the SemiBold present), styled and Nerd faces only if installed; the same in `Chrome.cpp` | demo (whitney, then relink of terminal, adele, enya, Ladybird's frontend) | whitney's tests; `demos/mojo-terminal/test` paints without `whitney-fonts` |
| 3 | `terminal COMMAND...` | demo | a line in mojo-terminal's browser test |
| 4 | `demos/landing/Dollyfile-landing`: core, posix, amy, cher-build, mojo-terminal, adele, enya; its `init.slop` and the tour's script; all of Ladybird's host modules declared | demo | `demos/landing/test/landing-browser.mjs`: first frame; the test fails if the image's packs exceed 5 MiB |
| 5 | `ladybird-whitney` without `ladybird.symbols` (its own package, `ladybird-symbols`) | demo | the package's metadata lacks the file; ladybird's tests |
| 6 | The script installs Ladybird and opens the tour; narrow screens offer it as a tile | demo | `landing-browser.mjs` (desktop: the tour's title appears); `landing-touch-browser.mjs` (Pixel 7: tile, tap, title) |
| 7 | The tour's documents | demo | `ladybird --headless=text file:///usr/share/dolly/tour/index.html` prints each step's heading; the folder is under 40 KiB |
| 8 | `cher:` links from `file:///usr/share/dolly/` | demo (frontend relink) | `landing-browser.mjs` clicks step 3 and reads the terminal's text; a `cher:` link served over HTTP does nothing |
| 9 | `href@0` and `boot()`'s `links` | page (trusted JavaScript: the review map row, `host/manifests.mjs`) | `test/host-modules.test.mjs`, `test/browser-apis.test.mjs`, a hostile case in `test/perimeter-browser.mjs`, new `test/href-browser.mjs` (named link offers the note; unknown name 404, no note; no tab without a click) |
| 10 | The landing route: `landing.html` (the mount, the static line, `<noscript>`, the fallback text where Dolly cannot start), written to the site's `index.html`; today's menu moves to `images/` unchanged; `agents/`, `licences/`, `changelog/` untouched | site | `test/site-browser.mjs` gains the root; a link check that the four static pages answer |
| 11 | Ladybird and the terminal by finger: fix what step 6's touch test finds | demo | `landing-touch-browser.mjs` scrolls the tour and taps a link |
| 12 | Launch budget in the release checklist: first-frame bytes and Ladybird-shown bytes computed from the catalog | site tooling | `scripts/release-checklist.sh` fails over budget |

To check before step 9: that a manifest with no kernel, contract or header leaves the image
build ID alone (build@0 is the precedent). If it does not, href waits for the next round and
steps 1 to 8 and 10 go without it: the page's line carries the links.

Order of value: 1, 2, 4, 10 give a live landing page with a terminal at 8 MiB. 5 to 8 add
Ladybird and the tour. 9 adds href.

## 8. Risks and how to measure them

| Risk | Measure |
| --- | --- |
| **Size creeps.** One `INSTALL` row can add megabytes | Step 12: the two sums from `dolly-*-system-snapshot.json`, as in section 2, at every release |
| **Start time is unknown.** 53 MiB and 137 MiB of Wasm to compile before Ladybird shows | Step 1, three browsers, cold and with the pack store warm. If Ladybird takes over 30 s on a PC, the tour's first steps move into the terminal's script and Ladybird stays a later step |
| **iPhone memory.** The kernel holds the files: 12 + 7 + 188 MiB raw, well inside 4 GiB. Ladybird is one threaded program under a 512 MiB ceiling, plus the browser's compiled code for 137 MiB of Wasm; a tab the phone ends shows nothing | WebKit with `test/fixtures/ios-cage.js` gives the address budget only. The phone's own limit needs the owner's device over LAN HTTPS. Until measured, Ladybird on a phone starts on a tap, and the landing page must be whole without it |
| **Ladybird stability.** A crash on the front page is the first impression | The script runs Ladybird as a child and prints its exit; the terminal and the page's line remain. `ladybird-crawl.mjs` over the tour's documents, 10 times |
| **No WebGPU, no memory64, no cross-origin isolation** | The page's static line and fallback text need none of them. Step 10's test opens the root with WebGPU off and with JavaScript off |
| **Offline and repeat visits.** Packs are kept; the route's code relies on the HTTP cache | Step 1's warm run counts requests; a second visit should fetch no pack |
| **href widens the perimeter by one module** | 60 to 80 lines of page JavaScript, one anchor; the hostile tests of step 9; the line count in `docs/browser-boundary.md` |
| **Open web in Ladybird on the front page.** The site's HTTP policy admits what it admits today | Unchanged by this sketch; the tour itself needs no network |
