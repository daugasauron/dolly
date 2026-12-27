# `grep -c` with several files does not say which count is whose

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: core,commands,0.1.13,parked

- `grep -c second *.html` prints bare counts. POSIX, like GNU's grep, puts the file's name and a colon before each count when there is more
  than one file. sbase's `grep.c` (ours is upstream's, unchanged) uses `many` only for the matching lines, not for the count.
- An assistant that counts over files gets numbers it cannot place. Found by Ladybird's whitney test (aa68234cc), which now counts them together.
- A change of `posix` rebuilds every image: with the next core round, beside `sort`'s options (20261222-233803). A patch as `config/sbase-od.patch`
  is one, or toybox's grep, which the company workspace gets anyway (20261223-160500).
- Done when `grep -c` over two files names both, with `-h` neither, in Dolly.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
