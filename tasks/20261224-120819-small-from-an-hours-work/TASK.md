# Three small places where a person's work is safe and the page says it badly

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: audit,sessions,ux,small,parked

## State

Found by running, 24 December 2026, against the 0.1.12 candidate (round/0.1.12, edf841846). Nothing is changed in the repo. Files: `work/swarm/audit/scratch-A2/work/`, `save2.log`, `full-*.log`, `files2.log`, `files-firefox.log`.

No work was lost in any of these. What held up is at the end.

## The finding

1. **A save says "locally" and not that the browser may delete it.** Each save asks the browser to keep the site's storage, and nothing looks at the answer (`host/snapshot/ui.mjs`, `persist()`). In the Chrome run it was no. The page then says "Saved work locally · /sessions lists your saves". Only the sessions page says that the browser may remove saves when space is short. The save knows of the case next to it: in a private window it warns that the work will be forgotten.
2. **"/sessions lists your saves" is no address.** The site's root forwards only `/` and `/llms.txt` (`scripts/export-cloudflare-pages.mjs`), so `/sessions` typed as it stands is a 404. The list is at `/v0.1.12/sessions/`. The same words stand in the message for a save that can't be opened. The page's first screen has no link to the list either; `/images/` has one.
3. **An offered download is gone after one click, whether the browser took it or not.** Run in Chrome with downloads denied: the offer disappears, and nothing says the file was not saved. The page can't learn of the refusal. The file is still in the sandbox, so `download FILE` again brings it back, but one has to know that.

## Ways to reconcile

1. Look at the answer of `persist()`, and when it is no, let the note say so: "Saved work in this browser, which may delete it when space is short. Export it to keep it for sure." Once per name is enough.
2. Let the root's `/sessions/` exist. The recommended page of 20261224-093601 does that, and then the words are true. Until then, let the note be a link to the version's list, as the save dialog already has.
3. Keep the offer after Save with "Save again" beside Dismiss, or let the note say "Not there? `download NAME` again".

All three are page side only; no image is rebuilt.

## Done when

A save with `persisted()` false says so; the address the note names opens the list; a refused download can be had again without knowing the command.

## What held up, so nobody looks again

- **Saving:** a full store (a 700 MB disk of its own, Chrome and Firefox) says "this browser has no room left for the site", the earlier save opens whole, the page asks before leaving, and after making room it saves again. The browser killed at three moments of a save: always a whole save, the old or the new. Two tabs: asked in both browsers, and "no" changes nothing. A program that writes all the while, and tmux's socket file, don't stop a save.
- **Files:** 3 GB up and down, empty files, spaces, umlauts, quotes, a leading dot, a name twice (refused, never overwritten), a slash (refused).
- **Network:** refused, cut, a 500 and a login page instead of a package end with an error, nothing half installed is left, and a second try works. The words are "I/O error" (20261224-024055).

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
