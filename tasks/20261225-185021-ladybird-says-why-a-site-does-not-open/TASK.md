# Ladybird does not say why a site does not open

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: ladybird,cher,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Lack:** for a site that does not let other sites read it (no `access-control-allow-origin`, such as example.com), Ladybird in cher says "Load failed: Request finished with error: Unable to connect". That reads as a broken network. A visitor who types their usual address meets this first.

**Seen:** 25 December, image `cher` of `round/unlock` with ladybird-whitney, Chrome, PC shape. ladybird.org and git-scm.com, which allow it, opened and looked right.

**Limit:** the page cannot tell a refusal from a dead line; the browser gives one error for both.

**Smallest fix:** the text of the error page: "This site can't be opened here. Either it doesn't let other sites read it, or there is no connection." and, below it, the links of the first page that do open. It rebuilds ladybird-whitney, so it waits for a round that builds it anyway.

**Check:** the image's browser test opens an address whose server sends no such header and reads that sentence.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
