# `grep -c` with several files does not say which count is whose

- STATUS: OPEN
- PRIORITY: 90
- TAGS: core,commands,0.1.13

- `grep -c second *.html` prints bare counts. POSIX, like GNU's grep, puts the file's name and a colon before each count when there is more
  than one file. sbase's `grep.c` (ours is upstream's, unchanged) uses `many` only for the matching lines, not for the count.
- An assistant that counts over files gets numbers it cannot place. Found by Ladybird's whitney test (aa68234cc), which now counts them together.
- A change of `posix` rebuilds every image: with the next core round, beside `sort`'s options (20261222-233803). A patch as `config/sbase-od.patch`
  is one, or toybox's grep, which the company workspace gets anyway (20261223-160500).
- Done when `grep -c` over two files names both, with `-h` neither, in Dolly.
