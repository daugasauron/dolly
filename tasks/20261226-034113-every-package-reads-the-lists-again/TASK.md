# Each installed package reads the catalog and its lists again

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: packages,speed,phone,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

Measured on house16, one Get of ripgrep in the finder, 26 December, Chrome, the swarm's own server.

| What came | Bytes |
|---|---|
| ripgrep's three archives | 1.7 MB |
| the catalog and 32 lists of files, before the archives | 4.2 MB (0.54 MB if compressed with gzip) |

1.7 s passed between the packages Worker's start (t 85.5) and the first archive (t 87.2), on a server on the same machine.

**Who asks:** the page's side, not amy. amy asks for one package. `host/packages/worker.mjs` loads the whole catalog and then
the lists of every image the package was built from (`loadPackagedSnapshotMetadata`), to check the package against them.

**Each time or only the first:** each time. Every read gets a new Worker, so nothing it loaded is kept. In one play the catalog
came 7 times (7.6 MB) and lists 165 times (13.6 MB), of which only 6.8 MB are different files. The archives themselves
were 43 MB, the picture's own included.

**On the published site it should be less, not measured:** the swarm's server sends everything uncompressed with `no-store`. The release
server answers an unchanged file with 304, so a second Get would ask again but not carry the lists again. The first would still
wait for all of them.

**What would mend it (page side, a host module, so not mine to write):** keep the packages Worker, or what it has loaded, for as long as
the page lives. A smaller first read needs a decision: whether the check against every input's list belongs to an install or, as for a page's
own image (`loadImageMetadata`), to the build and the release.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
