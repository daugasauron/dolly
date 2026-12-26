# Small things that hold up someone who follows our documents or builds a recipe in the page

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: audit,docs,npm,page,dollyfile,parked

## State

Found 24 December 2026 at main 069e5a4c0 by following README.md, docs/embedding.md and docs/npm.md, and by giving the site's "Run a Dollyfile" (0.1.11, Chrome) six recipes, five of them edited. "Seen" was run, "read" was not. Nothing is changed.

## The finding

The documents:

1. Seen: the guide's terminal greets with `amy install git` and `amy install python`. On a page of one's own amy looks in the image's own folder and says of `jq` "publishes no such package"; `git` and `python` were not tried. Nor is there `curl` in `default`, or `http@0`. The guide does not say that this image is a shell and little more.
2. Read: a save made in such a page is opened by `session: NAME`, which the page must pass itself. The save dialog and docs/sessions.md speak as if there were `/session/?name=NAME`, which only Dolly's own site has. Whoever saves and reloads the guide's page finds nothing.
3. Seen: the guide installs `dolly-host-html`, which `default` does not declare; the package's own README leaves it out.
4. Read: the project's page has no Save until the recipe gets `REQUIRES HOST snapshot@0`. Only a comment in `public/main.mjs:39` says so; docs/npm.md does not.
5. Seen, mended on the round: `npx dolly-build init` with no name prints the usage, not the packages.

The build pages. The log is good: it names the line and the reason of a failed step, a wrong word is told in the form with its line, and a missing file says "Failed to fetch". What is left:

6. Seen: after a failed build the page has one link, "Saved sessions". There is none back to the recipe, though the tab keeps its text (read, not tried).
7. Seen: the last line is `Dolly bootstrap failed with status 127`; "bootstrap" is our word for something else. The reason stands above it.
8. Seen: a wrong pin says `/Dollyfile-system: stale recipe pin`, with neither the line nor the right pin, which the page has.
9. Seen: a recipe's line is given as `FILE:/etc/dolly/upload.Dollyfile:14`, a path the person never wrote.
10. Read: if the catalog of images does not load, the form stays empty and says nothing (site/custom-dollyfile.mjs awaits it outside its `try`).
11. Read: after an error in the build panel of `build@0`, "Review Dollyfile" has nothing to show (host/build/ui.mjs, host/build/service.mjs).

## Ways to reconcile

1. (Recommended) 1 to 4 as sentences in the two documents. 6 to 8 in the page: "The build failed at line N: ...", with a link "Back to the recipe", and the pin the page knows. 10 with the form's own status line. All page side; no image is rebuilt. 9 comes from the engine (programs/dollyfile.c), which would rebuild everything: leave it, or let the page replace that path.
2. Only 2 and 6, which cost a person their work or their place.

## Done when

A person can save, reload and go on in the guide's page by following the guide alone, and every failed build shows its line and a way back.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
