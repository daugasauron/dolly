# A company that moves from 0.1.11 to 0.1.12

- STATUS: OPEN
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
- Direction: Dolly's page files are loaded under a name that changes with the version; the page says that files are there only after it has
  seen them, and keeps the offer until then; going back finds the old save. Then the whole upgrade again in both browsers.
- For a later version: a list of every older save, `older-saves.md` in this folder on `swarm/company-upgrade`.
- If a run shows work lost, or a workspace that does not start, 0.1.12 waits.
- Done when the upgrade, the way back and the open tab have run in both browsers, and `docs/company.md` says what a company has to do.
