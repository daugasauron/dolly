# A tab the phone puts away loses its work, and the page that comes back does not say so

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,page,snapshot,mobile,persistence,ux,parked

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

## The finding
A phone ends a tab in the background when it needs the memory, and Dolly takes much. When the person comes back, the browser loads the page again.

- **Never saved:** the image starts afresh. Nothing says that there was work, or that it is gone.
- **Saved once:** the address opens the save, so everything since is gone. The page is silent; only the save dialog, if opened, says "Restored NAME. Later changes need another save." (`host/snapshot/ui.mjs`, `update`).

The one guard is the browser's question on leaving (`beforeunload`, `host/snapshot/ui.mjs:75`). It is not asked when the system ends a tab. Nothing in `page/`, `host/` or `site/` listens for `visibilitychange` or reads `document.wasDiscarded`.

**The round has the piece that is missing.** Its `save(name, { quiet: true })` and `sessionUnsaved` let a page save by itself, and the company guide's page does so every two and a half to five minutes. The site's own pages do not: `git grep quiet round/0.1.12 -- site page` finds no caller. So a company's workspace loses minutes, and the public site everything since the last Ctrl+Shift+S.

Decided before, and not questioned here: a tab never saved is not asked about on leaving (20261113-140107-unsaved-leave). That was about a question before; this is about a sentence after. That phones do end such tabs is common knowledge about them, not measured with Dolly.

## Ways to reconcile
1. **Recommended,** both outside the core, after the round:
   - The site saves a session that has a name by itself, by the guide's rule. One place for that rule (`host/snapshot/ui.mjs`), which the guide then uses too, instead of a second copy.
   - The page notes in `sessionStorage` that it runs, and takes the note away when it is left in the ordinary way. A start that finds the note says: "This tab was put away by the browser. What was not saved is gone", with the time of the save it opened.
2. Save when the page is hidden. A small save may fit in the seconds a phone gives; one of 600 MB took 12 s in Chrome on a PC (20261113-140107-unverified-cases). Good beside 1, not in its place.
3. The sentence alone. Honest, but the work is still lost.

## Done when
A named session with a new file, the tab ended with `chrome://discards` or by killing its process: the file is there after coming back, or the page says what is missing and since when.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
