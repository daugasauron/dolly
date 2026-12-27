# A company that moves from 0.1.11 to 0.1.12

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: 0.1.12,npm,docs

- No test covers it with real packages; `test/npm-browser.mjs` updates from a made-up rc.0. Agent 02 builds a company's project from the real
  0.1.11 packages, works in it in both browsers, raises it to 0.1.12, and goes back; also with a tab open meanwhile.
- 0.1.11 shipped no `docs/company.md`. The project follows the guide written for those packages on `swarm/company-guide` (3c555750b).
- Read in the code, not yet seen in a run:
  - Each version keeps its saves in its own store. 0.1.12 cannot open a save of 0.1.11, only copy its files into a fresh start.
  - A company that raises only the packages keeps its old page, which has no link to those files. The work is in the browser, but nobody
    sees a way to it.
  - The guide's gateway does not tell a browser to ask for newer page files, so old and new files could mix for days.
- 0.1.11's half has run in both browsers: files changed, saved, opened again and saved again; nothing lost.
- Shown in both browsers (agent 02): after an upgrade at the same address a browser that had visited keeps running the old files, for about a
  tenth of their age; a reload mixes the new `index.html` with the old `main.mjs`. No work was lost, every page started. `no-cache` from the
  gateway helps only browsers that come later. Next try (cf09e9936, not run yet): the gateway's answer to `/me` tells each browser once to
  drop its cached files. A company with its own web server and no lifetimes in it needs a hard reload; "Upgrading" has to say so.
- With the real packages (46ed9a032, Chrome, 23 December 19:58): the visitor clicked "Take its files into a fresh start", the page said they
  were in `/workspace/recovered-…`, and that folder did not exist. After the next save the page no longer offered the old one. The 0.1.11 save
  was whole: back in 0.1.11 it opened by its name in the address. Likely cause, not proven: the new `main.mjs` over the browser's cached
  `browser.mjs` of 0.1.11, which ignores `recover` without an error. **This holds 0.1.12.**
- Cause proven in Chrome with the same kept profile: with an empty cache the files are there; after a reload 0.1.11's `boot()` runs under
  0.1.12's `main.mjs` and they are missing. The recovery itself is right.
- Decided (coordinator, agent 02's design): `dolly-build` puts each build in a folder named by its contents, and only `index.html` stays at
  the old address, so a page runs one version or fails plainly. The page says that files are there once the sandbox has reported them, and
  keeps the offer until then. New saves get a key of their own, so going back opens the old one. Then "Upgrading", true to the runs. What
  people wrote in their own sites must go on working. An old tab finds no new programs after an upgrade; it has to say so.
- 46ed9a032 also failed four of the company sites' tests: the gateway's new cookie, which the test's sign-on does not expect. A real one
  reads its own cookie; but one that drops cookies would make the gateway clear the cache at every start. Asked for instead: the new page asks
  another address than the old one, and only the old address clears.
- `swarm/company-upgrade` (47ed154c7; phases run at 419f2202c, once in Chrome and once in Firefox, no save lost or changed). The packs stay at
  one address, so that a changed page fetches no pack again; no cookie. After the upgrade: "It did not start" once, then the offer, and one
  click brings the files; back to 0.1.11 and forward again works; an old tab goes on and saves, but installs nothing. Skipping the guide's
  step 3 gives "It did not start" at every visit; the guide gets that symptom. The npm packages' test, the four sites, saves and the host tests
  run; then agent 03 with a full packaging and corp-saves-browser.mjs.
- da7b8cb74 is 0.1.12's commit unless agent 03 finds something: npm packages' test, the four sites, saves and a site replaced under a visitor
  passed once in Chromium and once in Firefox (at 47ed154c7, prose after it), host tests 546 of 546. Doing step 3 late mends the upgrade (Chrome,
  once). Left: a full packaging, corp-saves-browser.mjs, the release checks, the six stages.
- npm keeps an installed 0.1.12 though its bytes changed: agent 03's site and saves runs on 762494fb9 and 46ed9a032 had the packages of
  16964ae20, so "passed on 762494fb9" says nothing of the memory fix. The runs on 47ed154c7 are right (installed from nothing; the installed
  files compared with the tree and the release's bundle, the same). release-last.sh now installs from nothing and compares.
- Known gap: dolly-build does not see a `new URL(` written over several lines, and that file is then missing from the version's folder.
- The release checks on da7b8cb74 (source, lint and corp-saves in both browsers passed) stopped at the packages: the packer follows `new URL("./...",
  import.meta.url)` in what it packs and read the example in site-version.mjs's message as a file. fb4f93912 writes the example without `./`;
  the checks run again from the start on it. For the version after: a host test of the packer's search, which finds this in seconds.
- The release checks passed whole on fb4f93912 (packages and all sites from nothing, both browsers), and the six stages on edf841846, 0.1.12's
  commit, which adds cher-touch's wait alone (23 December, 21:41 to 22:26, 380 images reused).
- For a later version: a list of every older save, `older-saves.md` in this folder on `swarm/company-upgrade`.
- If a run shows work lost, or a workspace that does not start, 0.1.12 waits.
- Done when the upgrade, the way back and the open tab have run in both browsers, and `docs/company.md` says what a company has to do.

Closed, 27 December 2026. In the release: `docs/company.md`, fb4f93912; the upgrade ran in both browsers on 23 December. The npm runs of the candidate repeat it.
