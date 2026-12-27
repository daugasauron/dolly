# image builds rewrite existing packs

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: build,disk,parked

Seen in the final rebuild for 0.1.11 (work/night-1201, 22 December 00:50): of the first 155 packs
the image build wrote, 151 already existed under the same name (dist/packs/SHA256.snapshot.gz: the
same name is the same bytes), 1.1 GB rewritten as new inodes. Every other tree that shared the old
inode (the landing streams' and home-planner's trees, linked from it) then holds a second copy, so
a full rebuild needs the packs' size again in free disk, and the write is time spent for nothing.
work/night-2026-12-09/relink-packs.sh linked them back during the rebuild (601 packs, 1.6 GB in its
first pass).

Wanted: the image build leaves a content-named pack that exists in place (a pack is checked by its
name when read, so an existing one needs no rewrite). Measure a rebuild's pack writes and free disk
before and after.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
