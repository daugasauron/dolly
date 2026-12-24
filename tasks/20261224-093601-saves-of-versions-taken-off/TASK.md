# Work saved in a version that has left the site is still in the person's browser, but no page shows it

- STATUS: OPEN
- PRIORITY: 280
- TAGS: audit,sessions,release,site

## State

Found by reading and then run, 24 December 2026, at main 069e5a4c0 and round/0.1.12 (edf841846). It is so now: at 03:31 the coordinator asked the live site, and `/v0.1.4/` to `/v0.1.9/sessions/` answer 404, `/v0.1.10/` and `/v0.1.11/` answer 200. Nothing is changed in the repo.

Run in Chrome, Firefox and WebKit with the published files of 0.1.1, 0.1.5 and 0.1.11 and the 0.1.12 candidate on one address, a save made in each. Files: `work/swarm/audit/scratch-A2/work/` (`old.mjs`, `rescue.html`, `old-*.log`).

## The finding

Each version keeps its saves in a database of its own, `dolly-sessions-vVERSION` (`host/snapshot/session-store.mjs:13`), and only that version's `/sessions/` lists them. The site keeps versions until Pages' 20,000 files are reached; then the oldest leave (docs/development.md). With them goes the only page that knows their saves. Nobody is told, before or after:

- 0.1.12's list says "1 saved session" with four saves in the browser.
- Opened by name it says: "Session 'hour' was saved by another version of Dolly. Open /sessions to see saved sessions." That list does not show it, and `/sessions` without a version is a 404.
- docs/sessions.md names `/v0.1.9/sessions/` as the example; it is one of those gone.
- The release notes of 0.1.6 and 0.1.7 say that old versions are no longer online. They do not say that saves go with them.

### 1. The formats

| Saved in | Format | Today's `recover=1` | Read outside Dolly |
| --- | --- | --- | --- |
| 0.1.0 to 0.1.4 | 2: what differs from the image, no times | refused ("unsupported recovery format") | yes, run with 0.1.1 |
| 0.1.5 | 3: the same, with times | refused | yes, run with 0.1.5 |
| 0.1.6 to 0.1.9 | 4: the whole filesystem | takes `/home` and `/workspace` | the code that writes it is the same as in 0.1.11; not run with these four |
| 0.1.10 to 0.1.12 | 4 | run with 0.1.11: works | yes, run with 0.1.11 and 0.1.12 |

`recover=1` for another version's save is in round/0.1.12 only, and no page links to it for one.

The bytes can always be got out: they are gzip around one plain list (kind, length of the path, size, from format 3 the time, path, data). The prototype page reads all three formats in about 60 lines of JavaScript without any part of Dolly and makes a tar of `/home` and `/workspace`: names with spaces and umlauts, links and times came out right.

A `.dolly-session` file, which today's Export makes, is no help for these: import refuses another version's file and sends the person to "that version's sessions page" (`site/session-file.mjs`).

**A way that works today, without a release, for 0.1.6 to 0.1.9:** those versions kept their runtime in the browser when they saved. With the network off, `/v0.1.11/session/?name=NAME` opened from it although the server had answered 404 before; `download FILE` then brings files out. Run with 0.1.11 in Chrome; the list of files kept is the same since 0.1.6 and also holds `/sessions/` (not opened in the run), so the name need not be known. It fails where "Clear downloads" was pressed. In Firefox and WebKit the test's way of going offline refuses the address before the page is asked, so nothing is known there.

### 2. The smallest page

One file at `/sessions/`, outside the versions: list every `dolly-sessions-v*` database, with name, version, image, date and size; "Files" gives the tar, and for a version that is still online a link opens it there. It needs nothing of the version pages, no isolation headers and no Wasm, so no later version can break it or take it away.

- **Where it goes:** `scripts/export-cloudflare-pages.mjs` writes the root's few files itself (`_redirects`, `_headers`, `404.html`, `robots.txt`); this is one more. It needs a line in `_headers` for the Content-Security-Policy, which today's rules give to `/` and the versions only. `404.html`, which `/v0.1.9/session/?name=...` now shows, should link to it.
- **Finding the databases:** `indexedDB.databases()` is in Chrome, Firefox (since 126) and Safari (since 14); and it listed all four databases in a run of Chrome, of Firefox and of WebKit (Playwright's, not Safari itself). Without it the page tries the known names. In all three that found all four and made no empty database: a database that would be new is given up inside `upgradeneeded` (4 before, 4 after).
- It works per address: work saved on another domain is listed only by that domain's page.

### 3. Do the browsers keep them?

- 0.1.1 to 0.1.4 never asked for lasting storage. From 0.1.5 each save asks (`navigator.storage.persist()`), and does not look at the answer (`host/snapshot/ui.mjs`).
- In the run Chrome answered no: `persisted()` was false right after a save. The person is told "Saved work locally". Only the sessions page says that the browser may remove saves.
- Chrome and Firefox clear such storage only when the disk is short, the longest unused site first, and then all of a site at once. Safari also clears it after seven days of use of Safari without a visit to the site. (Both known of the browsers, not measured here.)

So most old saves on PCs are probably still there, and there are fewer every month. How many people have one cannot be known: nothing reports it.

## Ways to reconcile

1. **Recommended, and soon:** the page at `/sessions/`, the link in `404.html`, and a line in the changelog that says where old saves are. A new deployment of the published versions as they are; no version changes, no image is rebuilt. The prototype shows that it works; it lacks looks, a test and a limit for very large saves (it holds a file's bytes in pieces of the browser's own store).
2. With 0.1.12 or after: the versions' own `/sessions/` also name the other versions' saves, with "Recover files" (the code is on the round), and the save's message links to the list by its full address. Page side only. By itself it does not help with formats 2 and 3.
3. Keep every version's `/sessions/` online for ever. It would give back Export alone, in a file that nothing can import.
4. One database for all versions from now on. Tidier, but an older version would then meet newer saves, and it does nothing for those already lost to sight.

And a rule for the release checklist: no version leaves the site before the page at `/sessions/` shows its saves.

## Done when

A browser with saves from 0.1.1, 0.1.5, 0.1.9 and the newest version shows all of them at `/sessions/` on the live address, and gives the files of each.
