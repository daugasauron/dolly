The upload window says "into Dolly" on a page that carries another name

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: upload,npm,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Lack:** the upload window says "Upload one file into Dolly" (`host/upload/transport.mjs:136`), on a page that carries somebody else's name and look (the sailing club's, 25 December). No setting reaches it.
**Wanted:** the page's title in place of "Dolly": `Upload one file into ${document.title}`, as text, not markup, with "the sandbox" where the title is empty.
**Reaches:** the page's side of upload@0 only: no image is rebuilt. No clean workaround outside: a page would have to rewrite the module's dialog as it opens.

**Decided** (coordinator, 25 December): the page's title, as text; "the sandbox" where it is empty. Goes with the key change into `round/next-core`.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
